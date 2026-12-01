{ profile ? "starwisp" }:
assert builtins.elem profile [ "starwisp" "astrochicken" ];
{
  schema = 1;
  kind = "agni.fatline.farcaster-plan";
  target = {
    role = "farcaster";
    inherit profile;
    provider = "selected-at-deployment";
    guestOS = "fedora-coreos";
  };
  bootstrap = {
    configuration = "butane-to-ignition";
    firstBootOnly = true;
    embedRuntimeSecrets = false;
    profileSource = "qemu/coreos-live/profiles/${profile}/butane";
  };
  requiredServices = [ "redis" "logma" "skymill" "nginx" "squid" ];
  optionalServices = [ "probot" ];
  services = {
    redis = {
      owner = "agni";
      definition = "local/fatline/deployment.nix";
      current = "candidate-volatile-redis";
    };
    logma = {
      owner = "agni";
      definition = "local/fatline/deployment.nix";
      current = "candidate-quadlet";
    };
    skymill = {
      owner = "agni";
      definition = "local/fatline/deployment.nix";
      current = "candidate-quadlet";
    };
    nginx = {
      owner = "agni";
      definition = "local/fatline/deployment.nix";
      current = "conditional-redis-proxy-only";
      missing = "farcaster-ingress-profile";
    };
    squid = {
      owner = "agni";
      definition = "terraform/files/agni-squid.container";
      current = "legacy-terraform-quadlet";
      missing = "shared-provider-independent-quadlet";
    };
    probot = {
      owner = "probot-runtime";
      current = "separate-guest-qualification";
      optional = true;
    };
  };
  qualification = {
    sourceRevisions = "exact-40-hex-sha";
    artifacts = "unqualified";
    ignition = "unqualified";
    qemu = "unqualified";
    google = "unqualified";
    services = "unqualified";
  };
  activation = {
    allowed = false;
    reason = "composition-plan-only; no ISO, cloud image, or runtime qualification";
  };
}
