# Voting activity per voter in a project, for the admin audit: votes in the
# last 24 hours, the busiest hour of the last 7 days (with a flag when it is
# implausibly fast for considered comparisons), voided votes, last vote.
class Activity
  UNUSUAL_PER_HOUR = 120 # one comparison every 30 seconds for a whole hour

  def initialize(project, user_ids)
    votes = project.votes.where(voter_id: user_ids)
    @recent = votes.where(created_at: 24.hours.ago..).group(:voter_id).count
    @voided = votes.where.not(voided_at: nil).where(superseded_at: nil).group(:voter_id).count
    @last = votes.group(:voter_id).maximum(:created_at)
    hourly = votes.where(created_at: 7.days.ago..)
      .group(:voter_id, Arel.sql("date_trunc('hour', votes.created_at)")).count
    @peak = hourly.each_with_object(Hash.new(0)) { |((id, _), n), peak| peak[id] = n if n > peak[id] }
  end

  def for(user_id)
    peak = @peak[user_id]
    { votes_24h: @recent.fetch(user_id, 0), peak_hour: peak, unusual: peak >= UNUSUAL_PER_HOUR,
      voided: @voided.fetch(user_id, 0), last_vote_at: @last[user_id] }
  end
end
