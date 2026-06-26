# frozen_string_literal: true

require_relative '../../test_helper'

class Redmine::ApiTest::RateLimitingTest < Redmine::ApiTest::Base
  def setup
    super
    @store = ActiveSupport::Cache::MemoryStore.new
    Redmine::ApiRateLimiter.cache_store = @store
    Redmine::ApiRateLimiter.reset!
    @user = User.find_by_login('dlopper')
    @token = Token.create!(:user => @user, :action => 'api')
  end

  def teardown
    Redmine::ApiRateLimiter.reset!
    super
  end

  def test_under_limit_returns_ok
    with_settings :api_rate_limit_enabled => '1', :api_rate_limit_max => 3,
                  :api_rate_limit_period => 60 do
      2.times do
        get "/projects.json?key=#{@token.value}"
        assert_response :success
      end
    end
  end

  def test_over_limit_returns_429_with_retry_after
    travel_to Time.utc(2020, 6, 15, 12, 0, 0) do
      with_settings :api_rate_limit_enabled => '1', :api_rate_limit_max => 2,
                    :api_rate_limit_period => 60 do
        2.times { get "/projects.json?key=#{@token.value}" }
        get "/projects.json?key=#{@token.value}"
        assert_response :too_many_requests
        assert_equal '60', response.headers['Retry-After']
        assert_equal '2', response.headers['X-RateLimit-Limit']
        assert_equal '0', response.headers['X-RateLimit-Remaining']
      end
    end
  end

  def test_two_api_keys_rate_limited_independently
    user2 = User.find_by_login('jsmith')
    token2 = Token.create!(:user => user2, :action => 'api')

    with_settings :api_rate_limit_enabled => '1', :api_rate_limit_max => 2,
                  :api_rate_limit_period => 60 do
      2.times { get "/projects.json?key=#{@token.value}" }
      get "/projects.json?key=#{@token.value}"
      assert_response :too_many_requests

      get "/projects.json?key=#{token2.value}"
      assert_response :success
    end
  end

  def test_rate_limit_by_ip_without_api_key
    with_settings :api_rate_limit_enabled => '1', :api_rate_limit_max => 2,
                  :api_rate_limit_period => 60 do
      2.times { get '/projects.json', :env => { 'REMOTE_ADDR' => '10.0.0.99' } }
      get '/projects.json', :env => { 'REMOTE_ADDR' => '10.0.0.99' }
      assert_response :too_many_requests
    end
  end

  def test_invalid_api_key_rate_limited_by_ip
    with_settings :api_rate_limit_enabled => '1', :api_rate_limit_max => 2,
                  :api_rate_limit_period => 60 do
      2.times { get '/projects.json?key=not-a-real-token', :env => { 'REMOTE_ADDR' => '10.0.0.50' } }
      get '/projects.json?key=another-fake-token', :env => { 'REMOTE_ADDR' => '10.0.0.50' }
      assert_response :too_many_requests
    end
  end

  def test_rate_limit_disabled_when_setting_off
    with_settings :api_rate_limit_enabled => '0', :api_rate_limit_max => 1,
                  :api_rate_limit_period => 60 do
      3.times do
        get "/projects.json?key=#{@token.value}"
        assert_response :success
      end
    end
  end

  def test_no_rate_limit_when_rest_api_disabled
    with_settings :rest_api_enabled => '0', :login_required => '1',
                  :api_rate_limit_enabled => '1', :api_rate_limit_max => 1,
                  :api_rate_limit_period => 60 do
      3.times do
        get "/projects.json?key=#{@token.value}"
        assert_response :forbidden
        assert_not_equal 429, response.status
      end
    end
  end
end
