class ExtractionsController < ApplicationController
  def index
    @conversations = Conversation.order(updated_at: :desc).limit(50)
  end

  def create
    chatwoot_url = params[:chatwoot_url]
    api_key = params[:api_key]
    account_id = params[:account_id]
    limit = (params[:limit].presence || 5).to_i

    if chatwoot_url.blank? || api_key.blank? || account_id.blank?
      flash[:alert] = "Todos los campos (URL, API Key, Account ID) son obligatorios."
      redirect_to extractions_index_path
      return
    end

    # Use session ID for the stream channel so the view receives updates
    job_id = session.id.to_s

    # Enqueue Job
    ExtractionJob.perform_later(chatwoot_url, api_key, account_id, limit, job_id)

    # Render the stream placeholder immediately
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.update("progress_container_#{job_id}",
          partial: "extractions/progress_bar",
          locals: { percentage: 0, status: "Iniciando proceso..." }
        )
      end
      format.html { redirect_to extractions_index_path, notice: "Proceso iniciado en segundo plano..." }
    end
  end
end
