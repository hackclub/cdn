# frozen_string_literal: true

class ErrorPagesController < ApplicationController
  include JSONErrorResponses

  skip_before_action :require_authentication!
  skip_forgery_protection

  rescue_from StandardError, with: :render_bare

  def show
    @status = params[:status].to_i
    @error_id = request.env["sentry.error_event_id"]

    respond_to do |format|
      format.html { render status: @status }
      format.any do
        render_json_error(
          code: Rack::Utils::SYMBOL_TO_STATUS_CODE.key(@status) || :error,
          status: @status,
          message: Rack::Utils::HTTP_STATUS_CODES.fetch(@status, "Error")
        )
      end
    end
  end

  private

  # the page renders while the app may be broken (db down, etc), so never let the user lookup take it down
  def current_user
    super
  rescue StandardError
    nil
  end

  def render_bare(_exception)
    render plain: "#{@status} #{Rack::Utils::HTTP_STATUS_CODES[@status]}", status: @status || 500
  end
end
