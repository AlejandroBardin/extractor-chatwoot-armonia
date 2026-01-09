require "openai"

module Chatwoot
  class AiAnalyzer
    def initialize
      @client = OpenAI::Client.new(access_token: ENV["OPENAI_API_KEY"])
      @model = "gpt-4o-mini"
    end

    def analyze(conversations)
      puts "Analyzing #{conversations.count} conversations with OpenAI (#{@model})..."

      conversations.each do |conversation|
        analyze_single(conversation)
      end
    end

    def analyze_single(conversation)
      messages = conversation.raw_data.dig("messages") || []
      return if messages.empty?

      # Calculate Performance Metrics (kept for context, though less emphasized in new prompt)
      # metrics = calculate_metrics(messages)

      # Format transcript with Timestamps and Sender Name
      sorted_messages = messages.sort_by { |m| m["created_at"] }

      transcript = sorted_messages.map do |msg|
        is_agent = msg["message_type"] == 1

        sender_name = if is_agent
                        msg.dig("sender", "name") || "Bot/Agente"
        else
                        msg.dig("sender", "name") || "Cliente"
        end

        time_str = Time.at(msg["created_at"]).strftime("[%d/%m %H:%M]")
        content = msg["content"]

        "#{time_str} #{sender_name}: #{content}"
      end.join("\n")

      prompt = construct_prompt(transcript, conversation.external_id)

      begin
        response = @client.chat(
          parameters: {
            model: @model,
            messages: [ { role: "user", content: prompt } ],
            response_format: { type: "json_object" }
          }
        )

        result_json = response.dig("choices", 0, "message", "content")
        parsed_result = JSON.parse(result_json)

        # Merge with existing analysis or overwrite
        conversation.update(analysis: parsed_result)
        puts "  Analyzed conversation #{conversation.external_id}: Success"

      rescue StandardError => e
        puts "  Failed to analyze conversation #{conversation.external_id}: #{e.message}"
      end
    end

    def calculate_metrics(messages)
      # Sort by time
      sorted = messages.sort_by { |m| m["created_at"] }

      response_times = []
      last_customer_msg_time = nil

      sorted.each do |msg|
        is_agent = msg["message_type"] == 1 # 1 = Outgoing

        if !is_agent
          # Customer message
          last_customer_msg_time = msg["created_at"]
        elsif last_customer_msg_time
          # Agent response to a pending customer message
          diff_minutes = (msg["created_at"] - last_customer_msg_time) / 60.0
          response_times << diff_minutes
          last_customer_msg_time = nil # Reset
        end
      end

      if response_times.any?
        {
          avg_response_time: (response_times.sum / response_times.size).round(1),
          max_response_time: response_times.max.round(1),
          response_count: response_times.size
        }
      else
        { avg_response_time: 0, max_response_time: 0, response_count: 0 }
      end
    end

    def construct_prompt(transcript, conversation_id)
      <<~PROMPT
        **Rol:** Eres un experto en análisis de ventas de equipamiento de Pilates para la empresa "Armonía". Tu objetivo es analizar conversaciones de WhatsApp y clasificar el estado del prospecto.

        **Contexto del Negocio:**
        - Vendemos dos modelos principales: **Finger** (Económico/Lanzamiento) y **Premium Guatambú** (Alta gama).#{' '}
        - Los repuestos son una línea secundaria.#{' '}
        - Estamos en Recreo, Santa Fe. El flete es a cargo del cliente.#{' '}
        - Identificamos 4 opciones de pago (Cuotas, Transferencia 50/50, Seña para congelar, y Plan en 3 pagos).

        **Instrucciones de análisis:**
        Analiza el historial de mensajes y genera un JSON basado en estas dimensiones:

        1. **modelo_interes:** ["Finger", "Guatambú", "Ambos", "Repuestos", "Ninguno"].
        2. **cantidad:** Número total de unidades consultadas.
        3. **objecion_principal:** Identifica la traba: [Precio, Flete, Tiempo de Entrega, Calidad, Confianza, Forma de Pago, Ninguna].
        4. **perfil:** ['Emprendedor' (primer estudio), 'Dueño de Estudio' (renueva/amplía 3+ unidades), 'Particular' (para casa)].
        5. **intencion_inversion (1-10):** Qué tan serio es el interés monetario.
        6. **asesoria_necesaria (1-10):** Si pregunta por maderas, resortes o comparativas entre modelos.
        7. **riesgo_perdida (1-10):** Sube si menciona que "está viendo otras opciones" o si dejó de responder (Ghosting).
        8. **contexto:** Resumen de 1 frase sobre qué pasó en la charla.
        9. **posibles_mejoras:** Si el vendedor cometió errores, ¿qué debería mejorar? (Ej: tardó en responder, no ofreció cuotas, fue cortante). Si estuvo perfecto, poner "Ninguna".

        **Reglas de Oro (Aplicar en el razonamiento del próximo paso):**
        - Si consulta por Finger: El próximo paso DEBE ser enfatizar el ahorro de $410.000 vs precio de lista.
        - Si Asesoría > 7: Sugerir llamada o envío de video comparativo (Instagram).
        - Si Intención > 7 y Objeción es Precio: Sugerir Opción 3 o 4 (Seña de $200k).
        - Si el cliente es de lejos (Misiones, BsAs, etc.): Sugerir ayuda activa con logística de transportes conocidos.

        **Output format (JSON):**
        Debes responder EXCLUSIVAMENTE con un objeto JSON válido.
        {
          "cliente_nombre": string,
          "localidad": string,
          "contexto": string,
          "posibles_mejoras": string,
          "modelo_interes": string,
          "cantidad": number,
          "objecion_principal": string,
          "perfil": string,
          "intencion_inversion": number,
          "asesoria_necesaria": number,
          "riesgo_perdida": number,
          "proximo_paso_sugerido": string
        }

        === INPUT ===
        ID Conversación: #{conversation_id}
        TRANSCRIPCIÓN:
        #{transcript}
      PROMPT
    end
  end
end
