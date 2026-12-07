--!strict
-- Token bucket rate limiter for remotes. Each key (usually a Player) gets `burst`
-- tokens that refill at `rate` per second; every allowed call spends one.
-- Pure Luau: the caller passes the current time, so Lune can test it.

local RateLimiter = {}
RateLimiter.__index = RateLimiter

type Bucket = { tokens: number, at: number }

export type RateLimiter = typeof(setmetatable(
	{} :: { rate: number, burst: number, buckets: { [any]: Bucket } },
	RateLimiter
))

function RateLimiter.new(rate: number, burst: number): RateLimiter
	assert(rate > 0 and burst >= 1, "rate must be > 0 and burst >= 1")
	return setmetatable({ rate = rate, burst = burst, buckets = {} }, RateLimiter)
end

-- Returns true if the call is allowed (and spends a token).
function RateLimiter.allow(self: RateLimiter, key: any, now: number): boolean
	local bucket = self.buckets[key]
	if not bucket then
		bucket = { tokens = self.burst, at = now }
		self.buckets[key] = bucket
	end
	-- a clock that goes backwards never adds tokens
	local elapsed = math.max(0, now - bucket.at)
	bucket.tokens = math.min(self.burst, bucket.tokens + elapsed * self.rate)
	bucket.at = math.max(bucket.at, now)
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

-- Drops a key's bucket, for example when a player leaves.
function RateLimiter.forget(self: RateLimiter, key: any)
	self.buckets[key] = nil
end

return RateLimiter
