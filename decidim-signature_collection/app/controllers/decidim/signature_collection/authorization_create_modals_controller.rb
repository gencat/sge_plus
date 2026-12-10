# frozen_string_literal: true

module Decidim
  module SignatureCollection
    class AuthorizationCreateModalsController < Decidim::SignatureCollection::ApplicationController
      helper_method :authorizations, :authorize_action_path
      layout false

      def show
        enforce_permission_to :read, :authorization

        @candidacy_type = Decidim::SignatureCollection::CandidaciesType.find_by(id: params[:slug], organization: current_organization)
        render template: "decidim/authorization_modals/show"
      end

      def authorize_action_path(handler_name)
        authorizations.status_for(handler_name).current_path(redirect_url: URI(request.referer).path)
      end

      private

      def authorizations
        @authorizations ||= action_authorized_to("create", permissions_holder: @candidacy_type)
      end
    end
  end
end
