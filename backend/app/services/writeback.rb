# Writes a board's ranking back to the forge: the rank-bucket label and the
# rank and rating field values of each open issue on the board. Compares
# with what the last run wrote (writeback_states) and sends only changes;
# issues that left the board, or all of them when write-back is off, are
# cleaned up. Progress is saved per issue, so an interrupted run resumes.
class Writeback
  # Pause between changes, to stay clear of the forges' limits on writes.
  PAUSE = Rails.env.test? ? 0 : 0.3

  Target = Struct.new(:label, :rank_field, :rank, :rating_field, :rating, keyword_init: true) do
    def field_values = { rank_field => rank, rating_field => rating }.reject { |name, value| name.nil? || value.nil? }
    def empty? = label.nil? && field_values.empty?
  end
  NOTHING = Target.new.freeze

  def self.due_boards(now = Time.current)
    Board.where("writeback->>'enabled' = 'true'").select do |board|
      board.writeback_ran_at.nil? || board.writeback_ran_at <= now - board.writeback_config.interval + 5.minutes
    end
  end

  # For a deleted board: removes what it wrote, from copies of its states.
  def self.enqueue_cleanup(states)
    entries = states.map { it.attributes.slice(*%w[issue_id label rank_field rank rating_field rating node_id]) }
    WritebackJob.perform_later(nil, cleanup: entries) if entries.any?
  end

  def self.cleanup(entries)
    states = entries.map { WritebackState.new(it) }
    new(nil).apply({}, states, persist: false)
  end

  attr_reader :problems

  def initialize(board)
    @board = board
    @problems = []
  end

  def run
    config = @board.writeback_config
    targets = config.enabled? ? targets_for(config) : {}
    @config = config
    apply(targets, WritebackState.where(board: @board).to_a, persist: true)
    @board.update_columns(writeback_ran_at: Time.current, writeback_error: problems.uniq.join("\n").presence)
    self
  end

  def apply(targets, states, persist:)
    states_by_issue = states.index_by(&:issue_id)
    issues = Issue.includes(repository: :forge_instance).where(id: targets.keys | states_by_issue.keys)
    issues.group_by(&:repository).each do |repository, repo_issues|
      Repository.new(self, repository, persist:).write(repo_issues, targets, states_by_issue)
    rescue Forge::RateLimited
      raise
    rescue Forge::Error => e
      problems << "#{repository.full_path}: #{e.message}"
    end
    self
  end

  def board = @board
  def color_for(name) = @config ? @config.color_for(name) : WritebackConfig::LABEL_COLORS.first

  private

  # What each open issue on the board should carry, from the live ranking.
  def targets_for(config)
    snapshot = @board.live_snapshot
    return {} unless snapshot

    rows = snapshot.ratings.where(issue_id: @board.board_issues.select(:issue_id))
      .where(issue_id: Issue.where(state: "open").select(:id)).pluck(:issue_id, :rank, :score)
    rows.to_h do |issue_id, rank, score|
      [ issue_id, Target.new(label: config.label_for(rank),
        rank_field: config.rank_field, rank: config.rank_field && rank,
        rating_field: config.rating_field, rating: config.rating_field && score.round) ]
    end.reject { |_, target| target.empty? }
  end

  # The writes for one repository.
  class Repository
    def initialize(writeback, repository, persist:)
      @writeback = writeback
      @repository = repository
      @persist = persist
      @adapter = repository.forge_instance.adapter
      @support = @adapter.writeback_support(repository)
      @ensured = Set.new
    end

    def write(issues, targets, states)
      node_ids = node_ids_for(issues, targets, states)
      issues.each do |issue|
        state = states[issue.id]
        target = targets[issue.id] || NOTHING
        written = write_issue(issue, target, state, node_ids[issue.number] || state&.node_id)
        save(issue, state, written, node_ids[issue.number] || state&.node_id)
      end
    end

    private

    def problems = @writeback.problems

    # Returns what is on the issue afterwards, as a Target.
    def write_issue(issue, target, state, node_id)
      label = write_label(issue, target.label, state&.label)
      values = write_fields(issue, target.field_values, state&.field_values || {}, node_id)
      Target.new(label:, rank_field: target.rank_field && values.key?(target.rank_field) ? target.rank_field : nil,
        rank: values[target.rank_field], rating_field: target.rating_field && values.key?(target.rating_field) ? target.rating_field : nil,
        rating: values[target.rating_field])
    end

    def write_label(issue, wanted, current)
      return current if wanted == current
      unless @support[:labels]
        problems << "#{@repository.full_path}: labels can't be written (#{@support[:reason]})" if wanted
        return current
      end

      if wanted
        ensure_label(wanted)
        @adapter.add_issue_label(@repository, issue.number, wanted)
        pause
      end
      if current
        @adapter.remove_issue_label(@repository, issue.number, current)
        pause
      end
      wanted
    end

    # Returns the field values on the issue afterwards.
    def write_fields(issue, wanted, current, node_id)
      return current if wanted == current
      unless @support[:fields]
        problems << "#{@repository.full_path}: issue fields can't be written (#{@support[:reason]})" if wanted.any?
        return current
      end

      names = wanted.keys | current.keys
      changes = {}
      names.each do |name|
        next if wanted[name] == current[name]
        next problems << "#{@repository.full_path}: no number field “#{name}”" unless field_ids[name]

        changes[name] = wanted[name]
      end
      if changes.any?
        raise Forge::RequestError, "#{@repository.full_path}##{issue.number} not found" unless node_id

        @adapter.set_issue_fields(@repository, node_id, changes.transform_keys { field_ids.fetch(it) })
        pause
      end
      names.to_h { [ it, changes.key?(it) ? changes[it] : current[it] ] }.compact
    end

    def field_ids
      @field_ids ||= @adapter.number_fields(@repository)
    end

    def node_ids_for(issues, targets, states)
      return {} unless @support[:fields]

      numbers = issues.filter_map do |issue|
        wanted = (targets[issue.id] || NOTHING).field_values
        state = states[issue.id]
        issue.number if (wanted.any? || state&.field_values.present?) && state&.node_id.nil?
      end
      numbers.empty? ? {} : @adapter.issue_node_ids(@repository, numbers)
    end

    def ensure_label(name)
      return if @ensured.include?(name)

      @adapter.ensure_label(@repository, name, @writeback.color_for(name))
      @ensured << name
    end

    def save(issue, state, written, node_id)
      return unless @persist

      if written.empty?
        state&.destroy!
      else
        attributes = { label: written.label, rank_field: written.rank_field, rank: written.rank,
                       rating_field: written.rating_field, rating: written.rating, node_id: }
        if state
          state.update!(attributes) if attributes.any? { |key, value| state.public_send(key) != value }
        else
          WritebackState.create!(attributes.merge(board: @writeback.board, issue:))
        end
      end
    end

    def pause
      sleep(PAUSE) if PAUSE.positive?
    end
  end
end
