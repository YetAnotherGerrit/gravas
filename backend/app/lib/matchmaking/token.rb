module Matchmaking
  # A signed, expiring, single-use ticket for one matchup: which board, which
  # voter, which issue is shown left and right. The nonce becomes the vote's
  # matchup_nonce, whose unique index makes the token single-use.
  module Token
    TTL = 30.minutes
    Payload = Data.define(:board_id, :user_id, :left_id, :right_id, :nonce)

    module_function

    def issue(board:, user:, left_id:, right_id:)
      verifier.generate({ "b" => board.id, "u" => user.id, "l" => left_id, "r" => right_id,
                          "n" => SecureRandom.urlsafe_base64(18) }, expires_in: TTL, purpose: :matchup)
    end

    # The token's data if it is valid, unexpired and for this board and user.
    def verify(token, board:, user:)
      payload = verifier.verified(token.to_s, purpose: :matchup)
      return nil unless payload.is_a?(Hash) && payload["b"] == board.id && payload["u"] == user.id

      Payload.new(board_id: payload["b"], user_id: payload["u"], left_id: payload["l"], right_id: payload["r"],
        nonce: payload["n"])
    end

    def verifier
      Rails.application.message_verifier("gravas_matchup")
    end
  end
end
