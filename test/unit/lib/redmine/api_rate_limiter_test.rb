# frozen_string_literal: true

require_relative '../../../test_helper'

class Redmine::ApiRateLimiterTest < ActiveSupport::TestCase
  def setup
    @store = ActiveSupport::Cache::MemoryStore.new
    Redmine::ApiRateLimiter.cache_store = @store
    Redmine::ApiRateLimiter.reset!
  end

  def test_allow_returns_true_under_limit
    3.times do
      assert Redmine::ApiRateLimiter.allow?('test-key', :max => 3, :period => 60)
    end
  end

  def test_allow_returns_false_after_max_in_window
    3.times { Redmine::ApiRateLimiter.allow?('test-key', :max => 3, :period => 60) }
    assert_not Redmine::ApiRateLimiter.allow?('test-key', :max => 3, :period => 60)
  end

  def test_allow_returns_true_when_max_is_zero
    assert Redmine::ApiRateLimiter.allow?('test-key', :max => 0, :period => 60)
  end

  def test_check_does_not_raise_when_period_is_zero
    assert_nothing_raised do
      result = Redmine::ApiRateLimiter.check('test-key', :max => 2, :period => 0)
      assert result.allowed
    end
  end

  def test_bucket_key_hashes_input
    assert_equal Digest::SHA256.hexdigest('secret'),
                 Redmine::ApiRateLimiter.bucket_key('secret')
  end

  def test_different_keys_have_separate_buckets
    2.times { Redmine::ApiRateLimiter.allow?('key-a', :max => 2, :period => 60) }
    assert Redmine::ApiRateLimiter.allow?('key-b', :max => 2, :period => 60)
  end

  def test_remaining_decreases_with_use
    Redmine::ApiRateLimiter.allow?('test-key', :max => 5, :period => 60)
    assert_equal 4, Redmine::ApiRateLimiter.remaining('test-key', :max => 5, :period => 60)
  end

  def test_check_returns_result_with_remaining
    result = Redmine::ApiRateLimiter.check('test-key', :max => 3, :period => 60)
    assert result.allowed
    assert_equal 3, result.limit
    assert_equal 2, result.remaining
  end

  def test_check_denied_sets_zero_remaining
    2.times { Redmine::ApiRateLimiter.check('test-key', :max => 2, :period => 60) }
    result = Redmine::ApiRateLimiter.check('test-key', :max => 2, :period => 60)
    assert_not result.allowed
    assert_equal 0, result.remaining
  end

  def test_sliding_window_limits_boundary_burst
    max = 2
    period = 60
    travel_to Time.at(period - 1) do
      max.times { Redmine::ApiRateLimiter.check('burst-key', :max => max, :period => period) }
    end
    travel_to Time.at(period + 1) do
      result = Redmine::ApiRateLimiter.check('burst-key', :max => max, :period => period)
      assert_not result.allowed, 'sliding window should carry weight from previous window'
    end
  end

  def test_apply_headers_sets_rate_limit_headers
    response = ActionDispatch::TestResponse.new
    result = Redmine::ApiRateLimiter::Result.new(
      :allowed => true, :limit => 10, :remaining => 7, :retry_after => 60
    )
    Redmine::ApiRateLimiter.apply_headers!(response, result)
    assert_equal '10', response.headers['X-RateLimit-Limit']
    assert_equal '7', response.headers['X-RateLimit-Remaining']
    assert_nil response.headers['Retry-After']
  end

  def test_apply_headers_sets_retry_after_when_denied
    response = ActionDispatch::TestResponse.new
    result = Redmine::ApiRateLimiter::Result.new(
      :allowed => false, :limit => 2, :remaining => 0, :retry_after => 60
    )
    Redmine::ApiRateLimiter.apply_headers!(response, result)
    assert_equal '60', response.headers['Retry-After']
    assert_equal '0', response.headers['X-RateLimit-Remaining']
  end
end
