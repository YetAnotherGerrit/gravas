# Rating algorithms and the vote replay that feeds them.
#
# Every algorithm reports scores and uncertainties on a common Elo-like scale
# (1500 = average, ~350 = no information), so rankings and the board
# confidence read the same whichever algorithm a board uses.
module Ranking
  DEFAULT_SCORE = 1500.0
  MAX_UNCERTAINTY = 350.0

  # One vote as the algorithms see it. outcome: 1.0 = low won, 0.0 = high won,
  # 0.5 = tie. weight: role weight x decay, > 0.
  Match = Data.define(:low, :high, :outcome, :weight, :at)

  # Parameter specs per algorithm: default and allowed range.
  ALGORITHMS = {
    "elo" => { "k" => { default: 32.0, range: 1.0..200.0 } },
    "glicko2" => { "tau" => { default: 0.5, range: 0.1..2.0 },
                   "period_days" => { default: 1.0, range: 0.01..90.0 } },
    "bradley_terry" => { "prior" => { default: 1.0, range: 0.01..100.0 } },
    "weng_lin" => { "beta" => { default: 25.0 / 6, range: 0.1..50.0 } }
  }.freeze

  def self.algorithm(name)
    { "elo" => Elo, "glicko2" => Glicko2, "bradley_terry" => BradleyTerry, "weng_lin" => WengLin }.fetch(name)
  end

  # Params with defaults filled in; unknown keys dropped.
  def self.params_for(name, params)
    ALGORITHMS.fetch(name).to_h do |key, spec|
      value = params.to_h.with_indifferent_access[key]
      [ key, value.nil? || value == "" ? spec[:default] : Float(value) ]
    end
  end

  def self.param_errors(name, params)
    return [ "unknown algorithm" ] unless ALGORITHMS.key?(name)

    ALGORITHMS.fetch(name).filter_map do |key, spec|
      value = params.to_h.with_indifferent_access[key]
      next if value.nil? || value == ""

      number = Float(value, exception: false)
      "#{key} must be between #{spec[:range].min} and #{spec[:range].max}" unless number && spec[:range].cover?(number)
    end
  end
end
