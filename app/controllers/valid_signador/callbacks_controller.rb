# frozen_string_literal: true

module ValidSignador
  # Controller to handle callbacks from Signador service
  class CallbacksController < ApplicationController
    # Skip CSRF verification for callbacks from external service
    skip_before_action :verify_authenticity_token, only: [:create]

    # Receives the signed document from Signador service
    # rubocop:disable Decidim/EnforcePermissionTo, Decidim/OrganizationScopedFinder -- external Signador callback, authorized by the secret signador token
    def create
      vote = Decidim::SignatureCollection::CandidaciesVote.find_by(signador_token: params[:token_id])
      # rubocop:enable Decidim/EnforcePermissionTo, Decidim/OrganizationScopedFinder

      if vote.present?
        token = vote.signador_token
        current_candidacy = vote.candidacy

        response = fetch_signature(token)

        if response["status"] == "OK" && response["signResult"].present?
          begin
            signed_document = Base64.strict_decode64(response["signResult"].gsub(/\s+/, ""))
            return reject_signer(vote, current_candidacy, :signer_document_mismatch) unless ValidSignador::DocumentNumberComparison.match?(signed_document)
          rescue ArgumentError, ValidSignador::DocumentNumberComparison::InvalidDocument => e
            Rails.logger.warn("Unable to compare signer document number: #{e.class}")
            return reject_signer(vote, current_candidacy, :signer_document_unavailable)
          end

          vote.update!(encrypted_xml_doc_signed: Decidim::SignatureCollection::DataEncryptor.new(secret: Rails.application.secret_key_base).encrypt(signed_document))

          grant_download_for_signing_session(vote)

          redirect_to Decidim::SignatureCollection::Engine.routes.url_helpers.finish_candidacy_signatures_path(current_candidacy)
        else
          discard_unsigned_vote(vote)
          error_message = response["message"] || I18n.t("decidim.signature_collection.candidacy_votes.missing_signature")
          flash[:alert] = I18n.t("decidim.signature_collection.candidacy_votes.signature_error", message: error_message)
          redirect_to Decidim::SignatureCollection::Engine.routes.url_helpers.fill_personal_data_candidacy_signatures_path(current_candidacy)
        end
      else
        flash[:alert] = I18n.t("decidim.signature_collection.candidacy_votes.invalid_vote")
        redirect_to Decidim::SignatureCollection::Engine.routes.url_helpers.candidacies_path
      end
    end

    private

    def grant_download_for_signing_session(vote)
      session.delete(:downloadable_candidacy_vote_id)
      process_state = session[:valid_signador_process]&.with_indifferent_access
      return if process_state.blank?
      return unless process_state[:token] == vote.signador_token && process_state[:candidacy_id] == vote.candidacy.id

      session[:downloadable_candidacy_vote_id] = vote.id
    end

    def reject_signer(vote, candidacy, reason)
      discard_unsigned_vote(vote)
      flash[:alert] = I18n.t("decidim.signature_collection.candidacy_votes.#{reason}")
      redirect_to Decidim::SignatureCollection::Engine.routes.url_helpers.fill_personal_data_candidacy_signatures_path(candidacy)
    end

    def fetch_signature(token)
      ValidSignador::Client.new(session: session).get_signature(token: token)
    rescue ValidSignador::Error => e
      Rails.logger.error("Error getting signature from Signador: #{e.message}")
      { "status" => "KO", "message" => e.message }
    end

    # The vote is created before starting the signature process, so it must be
    # removed if the signature is not completed. A vote that is already signed is never removed.
    def discard_unsigned_vote(vote)
      vote.destroy if vote.encrypted_xml_doc_signed.blank?
    end
  end
end
