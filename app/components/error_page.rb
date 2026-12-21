# frozen_string_literal: true

class Components::ErrorPage < Components::Base
  COPY = {
    400 => [ "That request didn't make sense", "Something about it was malformed. Try again from the page you came from." ],
    404 => [ "Orph couldn't find that", "This page doesn't exist, or it moved. If you followed a file link, double check the URL." ],
    422 => [ "That didn't go through", "Your session may have expired. Refresh the page and try again." ],
    500 => [ "Something broke on our end", "It's not you. We've been notified and will take a look." ]
  }.freeze

  def initialize(status:, error_id: nil)
    @status = status
    @error_id = error_id
  end

  def view_template
    div(style: "max-width: 720px; margin: 0 auto; padding: 64px 24px 48px;") do
      div(style: "display: flex; align-items: center; gap: 32px; flex-wrap: wrap; padding: 32px; background: var(--bgColor-default, #fff); border: 1px solid var(--borderColor-default, #d0d7de); border-radius: 6px;") do
        img(src: orph_image, alt: "", width: 140, height: 140, style: "flex: 0 0 auto; filter: drop-shadow(0 6px 16px rgba(0, 0, 0, 0.12));")
        div(style: "flex: 1 1 260px; min-width: 0;") do
          render(Primer::Beta::Label.new(scheme: server_error? ? :danger : :secondary)) { "#{@status} #{status_text}" }
          h1(style: "font-size: 2rem; font-weight: 300; margin: 12px 0 8px;") { title }
          p(style: "color: var(--fgColor-muted, #656d76); margin: 0 0 20px;") { description }
          error_id_line if @error_id.present?
          actions
        end
      end
    end
  end

  private

  def title = COPY.dig(@status, 0) || status_text

  def description = COPY.dig(@status, 1) || (server_error? ? COPY.dig(500, 1) : COPY.dig(400, 1))

  def status_text = Rack::Utils::HTTP_STATUS_CODES.fetch(@status, "Error")

  def server_error? = @status >= 500

  def orph_image = server_error? ? "/orph-closed-mouth.svg" : "/orph-open-mouth.svg"

  def error_id_line
    p(style: "font-size: 12px; color: var(--fgColor-muted, #656d76); margin: 0 0 20px;") do
      plain "Error ID: "
      code(style: "font-size: 12px;") { @error_id }
    end
  end

  def actions
    div(style: "display: flex; gap: 8px; flex-wrap: wrap;") do
      a(href: root_path, class: "btn btn-primary") do
        render Primer::Beta::Octicon.new(icon: :home, mr: 1)
        plain "Back home"
      end
      if server_error?
        a(href: "https://github.com/hackclub/cdn/issues", class: "btn", target: "_blank", rel: "noopener") do
          render Primer::Beta::Octicon.new(icon: :"issue-opened", mr: 1)
          plain "Report an issue"
        end
      else
        a(href: doc_path("getting-started"), class: "btn") do
          render Primer::Beta::Octicon.new(icon: :book, mr: 1)
          plain "Docs"
        end
      end
    end
  end
end
