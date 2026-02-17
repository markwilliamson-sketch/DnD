# resque <= 3.x expects this constant, but Rails 7.1 removed it.
module ActiveJob
  module QueueAdapters
    AbstractAdapter = Class.new unless const_defined?(:AbstractAdapter)
  end
end
