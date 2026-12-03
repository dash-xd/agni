{
  # Stable, non-secret Redis namespace shared by the Fatline providers.
  scope = "fatline-prod";
  skymillStream = "fatline-prod:skymill:stream:github.webhooks";
  redis = { memoryMiB = 40; };
  # Per-provider Redis transport. TCP requires a separately qualified proxy.
  transports = { logma = "unix"; skymill = "unix"; };
  # Canonical CalVer references (YYYY.0M.0D[.MICRO], UTC). Published tags are immutable.
  # These initial date tags are RESERVED, not qualified or published yet.
  # Smoke must verify and publish the exact image IDs before activation.
  images = {
    redis = "localhost/nix-alpine/redis:qualified-2026.12.03";
    nginx = "localhost/fatline/nginx:2026.10.21";
    logma = "localhost/fatline/logma:2026.10.21";
    skymill = "localhost/fatline/skymill:2026.10.21";
    squid = "localhost/fatline/squid:2026.10.21";
  };
}
