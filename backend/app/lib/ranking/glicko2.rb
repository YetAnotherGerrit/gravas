module Ranking
  # Glicko-2 (Glickman 2012). Votes are grouped into rating periods of
  # period_days; within a period each game's contribution to v and delta is
  # multiplied by the vote's weight (a documented approximation: Glicko-2 has
  # no notion of weighted games). Idle periods widen the deviation.
  module Glicko2
    SCALE = 173.7178
    START_VOLATILITY = 0.06
    MAX_PHI = MAX_UNCERTAINTY / SCALE
    EPSILON = 0.000001

    Player = Struct.new(:mu, :phi, :sigma, :period)

    module_function

    def compute(issue_ids, matches, params)
      tau = params.fetch("tau")
      period_length = params.fetch("period_days") * 86_400.0
      players = Hash.new { |h, id| h[id] = Player.new(0.0, MAX_PHI, START_VOLATILITY, nil) }
      return finish(issue_ids, players) if matches.empty?

      start = matches.first.at.to_f
      matches.chunk_while { |a, b| period_of(a, start, period_length) == period_of(b, start, period_length) }.each do |batch|
        period = period_of(batch.first, start, period_length)
        games = Hash.new { |h, id| h[id] = [] }
        batch.each do |m|
          games[m.low] << [ m.high, m.outcome, m.weight ]
          games[m.high] << [ m.low, 1.0 - m.outcome, m.weight ]
        end
        games.each_key { idle!(players[it], period) }
        before = games.keys.to_h { [ it, players[it].dup ] }
        games.each { |id, list| rate!(players[id], list.map { |opp, s, w| [ before[opp], s, w ] }, tau, period) }
      end
      finish(issue_ids, players)
    end

    def period_of(match, start, length) = ((match.at.to_f - start) / length).floor

    # Periods without games since the player's last one widen phi.
    def idle!(player, period)
      return player.period = period - 1 if player.period.nil?

      idle = period - player.period - 1
      player.phi = [ Math.sqrt(player.phi**2 + idle * player.sigma**2), MAX_PHI ].min if idle.positive?
    end

    def rate!(player, games, tau, period)
      g = ->(phi) { 1.0 / Math.sqrt(1.0 + 3.0 * phi**2 / Math::PI**2) }
      inv_v = 0.0
      sum = 0.0
      games.each do |opp, s, w|
        gj = g.(opp.phi)
        e = 1.0 / (1.0 + Math.exp(-gj * (player.mu - opp.mu)))
        inv_v += w * gj**2 * e * (1.0 - e)
        sum += w * gj * (s - e)
      end
      return if inv_v <= 0

      v = 1.0 / inv_v
      delta = v * sum
      sigma = volatility(player.phi, player.sigma, v, delta, tau)
      phi_star = Math.sqrt(player.phi**2 + sigma**2)
      player.phi = [ 1.0 / Math.sqrt(1.0 / phi_star**2 + 1.0 / v), MAX_PHI ].min
      player.mu += player.phi**2 * sum
      player.sigma = sigma
      player.period = period
    end

    # Step 5 of the paper (Illinois algorithm).
    def volatility(phi, sigma, v, delta, tau)
      a = Math.log(sigma**2)
      f = lambda do |x|
        ex = Math.exp(x)
        (ex * (delta**2 - phi**2 - v - ex)) / (2.0 * (phi**2 + v + ex)**2) - (x - a) / tau**2
      end
      big_a = a
      if delta**2 > phi**2 + v
        big_b = Math.log(delta**2 - phi**2 - v)
      else
        k = 1
        k += 1 while f.(a - k * tau) < 0
        big_b = a - k * tau
      end
      fa = f.(big_a)
      fb = f.(big_b)
      100.times do
        break if (big_b - big_a).abs <= EPSILON

        c = big_a + (big_a - big_b) * fa / (fb - fa)
        fc = f.(c)
        if fc * fb <= 0
          big_a = big_b
          fa = fb
        else
          fa /= 2.0
        end
        big_b = c
        fb = fc
      end
      Math.exp(big_a / 2.0)
    end

    def finish(issue_ids, players)
      issue_ids.to_h do |id|
        p = players.key?(id) ? players[id] : Player.new(0.0, MAX_PHI, START_VOLATILITY, nil)
        [ id, [ DEFAULT_SCORE + SCALE * p.mu, SCALE * p.phi ] ]
      end
    end
  end
end
