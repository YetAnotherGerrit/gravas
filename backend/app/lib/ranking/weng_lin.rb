module Ranking
  # Weng-Lin Bayesian approximation (Weng & Lin 2011), Bradley-Terry full-pair
  # model as in OpenSkill, for two "teams" of one. mu/sigma updates are scaled
  # by the vote's weight. Native scale mu=25, sigma=25/3; reported on the Elo
  # scale.
  module WengLin
    MU = 25.0
    SIGMA = 25.0 / 3
    KAPPA = 0.0001
    TO_ELO = MAX_UNCERTAINTY / SIGMA

    module_function

    def compute(issue_ids, matches, params)
      beta = params.fetch("beta")
      mu = Hash.new(MU)
      var = Hash.new(SIGMA**2)
      matches.each do |m|
        a = m.low
        b = m.high
        c = Math.sqrt(var[a] + var[b] + 2.0 * beta**2)
        pa = 1.0 / (1.0 + Math.exp((mu[b] - mu[a]) / c))
        pb = 1.0 - pa
        omega_a = var[a] / c * (m.outcome - pa)
        omega_b = var[b] / c * ((1.0 - m.outcome) - pb)
        delta_a = Math.sqrt(var[a]) / c * var[a] / c**2 * pa * pb
        delta_b = Math.sqrt(var[b]) / c * var[b] / c**2 * pa * pb
        mu[a] += m.weight * omega_a
        mu[b] += m.weight * omega_b
        var[a] *= [ 1.0 - m.weight * delta_a, KAPPA ].max
        var[b] *= [ 1.0 - m.weight * delta_b, KAPPA ].max
      end
      issue_ids.to_h { [ it, [ DEFAULT_SCORE + (mu[it] - MU) * TO_ELO, Math.sqrt(var[it]) * TO_ELO ] ] }
    end
  end
end
