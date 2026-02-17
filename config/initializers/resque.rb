redis_url = ENV.fetch("REDIS_URL", "redis://127.0.0.1:6379/0")
redis_namespace = "dnd:#{Rails.env}"

Resque.redis = Redis::Namespace.new(redis_namespace, redis: Redis.new(url: redis_url))
Resque.inline = Rails.env.test?

Resque.after_fork do |_job|
  ActiveRecord::Base.establish_connection
end
