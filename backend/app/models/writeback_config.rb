# A board's write-back settings (boards.writeback): which rank-bucket label
# each issue gets, and which forge issue fields receive its rank and rating.
# Everything written names its board, since an issue can be on several
# boards: label names and fields belong to one board of the project only.
class WritebackConfig
  CADENCES = { "hourly" => 1.hour, "daily" => 1.day, "weekly" => 1.week }.freeze
  NAME_MAX = 50 # GitHub's label name limit
  BUCKETS_MAX = 10
  # Colors of newly created labels, best bucket first.
  LABEL_COLORS = %w[b60205 d93f0b fbca04 0e8a16 1d76db 5319e7 006b75 c5def5 bfd4f2 ededed].freeze

  def self.normalize(raw)
    raw = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h
    raw = raw.deep_stringify_keys
    labels = Array(raw["labels"]).filter_map do |entry|
      entry = entry.to_h.stringify_keys
      top = entry["top"].is_a?(Integer) ? entry["top"] : Integer(entry["top"].to_s.strip, exception: false)
      name = entry["name"].to_s.strip
      next if entry["top"].to_s.strip.empty? && name.empty?

      { "top" => top || entry["top"].to_s, "name" => name }
    end
    {
      "enabled" => ActiveModel::Type::Boolean.new.cast(raw["enabled"]) || false,
      "cadence" => raw["cadence"].presence || "daily",
      "labels" => labels.sort_by { it["top"].is_a?(Integer) ? it["top"] : Float::INFINITY },
      "rank_field" => raw["rank_field"].to_s.strip.presence,
      "rating_field" => raw["rating_field"].to_s.strip.presence
    }
  end

  def initialize(board)
    @board = board
    @config = self.class.normalize(board.writeback)
  end

  def enabled? = @config["enabled"]
  def cadence = @config["cadence"]
  def interval = CADENCES.fetch(cadence, 1.day)
  def labels = @config["labels"]
  def rank_field = @config["rank_field"]
  def rating_field = @config["rating_field"]
  def label_names = labels.map { it["name"] }
  def field_names = [ rank_field, rating_field ].compact

  # The label of the best bucket the rank falls into, or nil.
  def label_for(rank)
    labels.find { rank <= it["top"] }&.fetch("name")
  end

  def color_for(name)
    LABEL_COLORS[label_names.index(name) || 0] || LABEL_COLORS.last
  end

  def errors
    errors = []
    errors << "cadence is invalid" unless CADENCES.key?(cadence)
    errors << "has too many label buckets (at most #{BUCKETS_MAX})" if labels.size > BUCKETS_MAX
    labels.each do |entry|
      top, name = entry.values_at("top", "name")
      errors << "bucket size must be a whole number from 1 to 10000" unless top.is_a?(Integer) && top.between?(1, 10_000)
      errors << "label name can't be blank" if name.empty?
      errors << "label name “#{name}” is too long (at most #{NAME_MAX} characters)" if name.length > NAME_MAX
      errors << "label name “#{name}” must not contain commas" if name.include?(",")
    end
    tops = labels.map { it["top"] }
    errors << "each bucket size can be used once" if tops.uniq.size < tops.size
    names = label_names.map(&:downcase)
    errors << "each label name can be used once" if names.uniq.size < names.size
    errors << "rank and rating need different fields" if rank_field && rank_field == rating_field
    field_names.each { errors << "field name “#{it}” is too long" if it.length > 100 }
    errors << "choose at least one label bucket or field" if enabled? && labels.empty? && field_names.empty?
    errors.concat(conflicts)
    errors
  end

  private

  # Labels and fields must belong to one board of the project.
  def conflicts
    others = @board.project ? @board.project.boards.where.not(id: @board.id).to_a : []
    taken_labels = others.flat_map { WritebackConfig.new(it).label_names.map(&:downcase) }
    taken_fields = others.flat_map { WritebackConfig.new(it).field_names.map(&:downcase) }
    errors = label_names.select { taken_labels.include?(it.downcase) }.map { "label “#{it}” is used by another board" }
    errors + field_names.select { taken_fields.include?(it.downcase) }.map { "field “#{it}” is used by another board" }
  end
end
