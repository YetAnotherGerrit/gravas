# Records a vote (left|right|tie) or a skip for a matchup token. A vote on a
# pair the voter already decided supersedes the earlier vote.
class VoteRecorder
  CHOICES = %w[left right tie].freeze

  class Error < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super(code.to_s)
    end
  end

  def initialize(board, user, token)
    @board = board
    @user = user
    @token = token
  end

  def vote!(choice)
    raise Error, :invalid_choice unless CHOICES.include?(choice)

    record_vote!(choice).tap { Board.request_recompute(@board.project.board_ids) }
  end

  def skip!
    data = verified!
    low, high = Vote.ordered_pair(data.left_id, data.right_id)
    Skip.upsert({ project_id: @board.project_id, voter_id: @user.id, issue_low_id: low, issue_high_id: high,
                  created_at: Time.current }, unique_by: :index_skips_unique_pair)
  end

  private

  def record_vote!(choice)
    data = verified!
    low, high = Vote.ordered_pair(data.left_id, data.right_id)
    outcome = case choice
    when "tie" then "tie"
    when "left" then data.left_id == low ? "low" : "high"
    else data.right_id == low ? "low" : "high"
    end
    attempts = 0
    begin
      Vote.transaction do
        raise Error, :matchup_used if Vote.exists?(matchup_nonce: data.nonce)

        now = Time.current
        @board.project.votes.active.where(voter_id: same_person_ids, issue_low_id: low, issue_high_id: high)
          .update_all(superseded_at: now)
        Vote.create!(project_id: @board.project_id, issue_low_id: low,
          issue_high_id: high, outcome:, voter: @user, origin_board: @board, matchup_nonce: data.nonce, created_at: now)
      end
    rescue ActiveRecord::RecordNotUnique
      raise Error, :matchup_used if Vote.exists?(matchup_nonce: data.nonce)
      # Two votes on the same pair at once: the other one won; supersede it.
      attempts += 1
      retry if attempts < 2
      raise
    end
  end

  # The voter plus their deleted earlier accounts (matched by identity
  # tombstones): a new vote replaces the old account's vote on the pair.
  def same_person_ids
    @same_person_ids ||= [ @user.id, *IdentityTombstone.user_ids_for(@user.identities.includes(:forge_instance)) ]
  end

  def verified!
    data = Matchmaking::Token.verify(@token, board: @board, user: @user)
    raise Error, :invalid_matchup unless data
    raise Error, :issue_left_board unless @board.board_issues.where(issue_id: [ data.left_id, data.right_id ]).count == 2

    data
  end
end
