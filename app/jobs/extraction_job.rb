class ExtractionJob < ApplicationJob
  queue_as :default

  def perform(chatwoot_url, api_key, account_id, limit, job_id)
    # Broadcast Initial State
    broadcast_progress(job_id, 0, limit, "Iniciando extracción...")

    begin
      # 1. Fetch
      fetcher = Chatwoot::Fetcher.new(chatwoot_url, api_key, account_id)

      # We need to modify Fetcher to support progress, but for now let's just fetch all
      # and then analyze one by one to show progress during analysis (which is the slow part).
      # Or better, we can just fetch and then iterate.

      broadcast_progress(job_id, 10, limit, "Descargando datos de Chatwoot...")
      conversations = fetcher.fetch_latest(limit: limit)

      if conversations.empty?
        broadcast_error(job_id, "No se encontraron conversaciones.")
        return
      end

      # 2. Analyze
      analyzer = Chatwoot::AiAnalyzer.new
      total = conversations.count

      conversations.each_with_index do |conversation, index|
        # Analysis
        if ENV["OPENAI_API_KEY"].present?
          analyzer.send(:analyze_single, conversation) # Using send to access private method or we should make it public
        end

        # Calculate percentage (10% to 100%)
        # fetched (10%) + (current/total * 90%)
        progress_pct = 10 + (((index + 1).to_f / total) * 90).to_i

        broadcast_progress(job_id, progress_pct, limit, "Analizando chat #{index + 1} de #{total}...")
      end

      # 3. Complete
      broadcast_complete(job_id, total)

    rescue StandardError => e
      Rails.logger.error(e)
      broadcast_error(job_id, "Error: #{e.message}")
    end
  end

  private

  def broadcast_progress(job_id, percentage, total_count, status_text)
    Turbo::StreamsChannel.broadcast_update_to(
      "extractions_#{job_id}",
      target: "progress_container_#{job_id}",
      parsed: true,
      partial: "extractions/progress_bar",
      locals: { percentage: percentage, status: status_text }
    )
  end

  def broadcast_complete(job_id, count)
    # Reload the page or replace the list. For simplicity, let's show a "Complete" button or auto-refresh.
    Turbo::StreamsChannel.broadcast_replace_to(
      "extractions_#{job_id}",
      target: "progress_container_#{job_id}",
      html: "<div class='alert alert-success'>¡Listo! #{count} conversaciones procesadas. <a href='javascript:location.reload()' style='font-weight:bold;'>Recargar página</a> para ver resultados.</div>"
    )
  end

  def broadcast_error(job_id, message)
    Turbo::StreamsChannel.broadcast_replace_to(
      "extractions_#{job_id}",
      target: "progress_container_#{job_id}",
      html: "<div style='color: red; padding: 1rem; background: #fee;'>#{message}</div>"
    )
  end
end
