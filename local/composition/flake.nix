{
  description = "Agni service-composition profiles consumed by Nix-Alpine";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/c555305170f8bdcc9d420912c04cdf3d6d61d08c";
  inputs.nix-alpine.url = "github:dash-xd/nix-alpine/d9f940a9c825ccc678f001b35948dc401849a5bf";

  outputs = { self, nixpkgs, nix-alpine }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);
      mkKernel = system: import "${nix-alpine}/lib/composition.nix" { lib = nixpkgs.lib; };

      mkDomain = kernel: name: services: kernel.mkComponent {
        inherit name services;
        repository = "agni/local/composition";
        revision = "self";
        outputs = [ "quadlet" "qualification" ];
      };

      profiles = kernel: let
        componentRedis = mkDomain kernel "redis" { redis = { image = "redis#image"; archive = ".artifacts/archives/redis.tar.gz"; }; };
        componentLogma = mkDomain kernel "logma" { logma = { image = "logma#image"; archive = ".artifacts/archives/logma.tar.gz"; requires = [ "redis" ]; }; };
        componentSkymill = mkDomain kernel "skymill" { skymill = { image = "skymill#image"; archive = ".artifacts/archives/skymill.tar.gz"; requires = [ "logma" ]; }; };
        componentNginx = mkDomain kernel "nginx" { nginx = { image = "nginx#image"; archive = ".artifacts/archives/nginx.tar.gz"; requires = [ "redis" ]; }; };
        componentSquid = mkDomain kernel "squid" { squid = { image = "squid#image"; archive = ".artifacts/archives/squid.tar.gz"; requires = [ "nginx" ]; }; };
      in rec {
        logma = kernel.mkProfile {
          name = "logma";
          components = [ componentRedis componentLogma ];
          policies = [ "logmash-observation" ];
        };
        logma-skymill = kernel.mkProfile {
          name = "logma-skymill";
          parentName = "logma";
          components = [ componentRedis componentLogma componentSkymill ];
          policies = [ "stream-settlement" ];
        };
        fatline = kernel.mkProfile {
          name = "fatline";
          parentName = "logma-skymill";
          components = [ componentRedis componentLogma componentSkymill componentNginx ];
          policies = [ "fatline-network" ];
        };
        farcaster-candidate = kernel.mkProfile {
          name = "farcaster-candidate";
          parentName = "fatline";
          components = [ componentRedis componentLogma componentSkymill componentNginx componentSquid ];
          policies = [ "squid-deny-by-default" "candidate-egress" ];
        };
      };

      mkOutputs = system:
        let
          pkgs = import nixpkgs { inherit system; };
          kernel = mkKernel system;
          profileSet = profiles kernel;
          qualification = import "${nix-alpine}/lib/qualification.nix" { inherit pkgs; };
          fatlineConfig = import ../fatline/composition-config.nix;
          renderTopology = profileName: profile:
            import ../fatline/composition.nix {
              inherit pkgs;
              profile = profileName;
              lib = pkgs.lib;
              config = fatlineConfig;
              components = fatlineConfig.images;
              enabled = map (component: component.name) profile.components;
            };
          outputFor = profileName: profile:
            let
              manifest = pkgs.writeText "${profileName}-manifest.json"
                (builtins.toJSON (kernel.mkManifest { inherit profile system; }));
              oci = pkgs.writeText "${profileName}-oci.json"
                (builtins.toJSON {
                  schema = 1;
                  profile = profileName;
                  runtime_engine = "podman";
                  services = (kernel.mkManifest { inherit profile system; }).services;
                  archives = map (service: service.archive) (kernel.mkManifest { inherit profile system; }).services;
                  image_bytes = "provided-by-component-flakes";
                });
              topology = renderTopology profileName profile;
              static = pkgs.writeShellApplication {
                name = "agni-${profileName}-static";
                runtimeInputs = [ pkgs.coreutils ];
                text = ''
                  test -s ${manifest}
                  test -d ${topology}/quadlets
                  echo "AGNI_PROFILE_STATIC=passed profile=${profileName} topology=${topology}"
                '';
              };
              runtime = pkgs.writeShellApplication {
                name = "agni-${profileName}-runtime";
                runtimeInputs = [ pkgs.bash pkgs.coreutils pkgs.podman pkgs.python3 ];
                text = ''
                  exec ${pkgs.bash}/bin/bash ${./profile-runtime.sh} ${manifest}
                '';
              };
            in qualification {
              inherit profileName manifest static oci;
              inherit runtime;
            };
        in nixpkgs.lib.foldl' (result: name: result // outputFor name profileSet.${name}) {}
          (builtins.attrNames profileSet);
    in {
      packages = forAllSystems mkOutputs;
    };
}
