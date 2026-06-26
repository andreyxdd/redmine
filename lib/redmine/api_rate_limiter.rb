# frozen_string_literal: true

require 'digest'

module Redmine
  class ApiRateLimiter
    Result = Struct.new(:allowed, :limit, :remaining, :retry_after, :keyword_init => true)

    class << self
      def cache_store=(store)
        @cache_store = store
      end

      def cache_store
        @cache_store ||= begin
          config = Rails.application.config.redmine_api_rate_limit_cache_store
          ActiveSupport::Cache.lookup_store(config) if config
        end
      end

      def check(key, max:, period:)
        return Result.new(:allowed => true, :limit => max, :remaining => max, :retry_after => 1) if max <= 0 || period <= 0

        now = Time.now.to_i
        window = now / period
        elapsed = (now % period).to_f / period
        prev_count = cache_store.read(counter_key(key, window - 1, period)).to_i
        curr_count = cache_store.increment(counter_key(key, window, period), 1, :expires_in => period * 2)
        weighted = prev_count * (1.0 - elapsed) + curr_count.to_i
        allowed = weighted <= max
        remaining = allowed ? [max - weighted.ceil, 0].max : 0
        remaining = [remaining, max].min
        retry_after = [period - (now % period), 1].max

        Result.new(
          :allowed => allowed,
          :limit => max,
          :remaining => remaining,
          :retry_after => retry_after
        )
      end

      def apply_headers!(response, result)
        response.headers['X-RateLimit-Limit'] = result.limit.to_s
        response.headers['X-RateLimit-Remaining'] = result.remaining.to_s
        response.headers['Retry-After'] = result.retry_after.to_s unless result.allowed
      end

      def allow?(key, max:, period:)
        check(key, :max => max, :period => period).allowed
      end

      def remaining(key, max:, period:)
        return max if max <= 0 || period <= 0

        now = Time.now.to_i
        window = now / period
        elapsed = (now % period).to_f / period
        prev_count = cache_store.read(counter_key(key, window - 1, period)).to_i
        curr_count = cache_store.read(counter_key(key, window, period)).to_i
        weighted = prev_count * (1.0 - elapsed) + curr_count
        [max - weighted.ceil, 0].max.clamp(0, max)
      end

      def bucket_key(key)
        Digest::SHA256.hexdigest(key.to_s)
      end

      def reset!
        cache_store.clear if cache_store.respond_to?(:clear)
      end

      private

      def counter_key(key, window, period)
        "api_rate:#{bucket_key(key)}:#{window}:#{period}"
      end
    end
  end
end
