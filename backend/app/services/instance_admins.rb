# GRAVAS_INSTANCE_ADMINS: comma-separated "host:login" handles, e.g.
# "github.com:octocat, gitlab.example.org:alice". Matching users become instance
# admins at login. When set, the "first login becomes admin" rule is off.
module InstanceAdmins
  def self.configured
    ENV.fetch("GRAVAS_INSTANCE_ADMINS", "").split(",").map { |h| h.strip.downcase }.reject(&:empty?)
  end
end
