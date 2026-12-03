{ pkgs, lib, config, components ? config.images, profile ? "fatline", enabled ? [ "redis" "nginx" "logma" "skymill" "squid" ] }:
let
  inherit (config) redis scope skymillStream;
  # Composition consumes caller-selected image references; Agni owns topology.
  # The defaults remain reserved placeholders until release-ledger verification.
  images = components;
  has = name: lib.elem name enabled;
  useProxy = has "nginx";
  validScope = assert lib.assertMsg (builtins.match "[A-Za-z0-9_.-]+" scope != null) "Fatline scope must be one non-empty Redis name segment";
    assert lib.assertMsg (skymillStream == "${scope}:skymill:stream:github.webhooks") "Skymill stream must use the configured Fatline scope"; true;
  validMemory = assert lib.assertMsg (redis.memoryMiB == 40) "Only the 40 MiB Redis profile is qualified"; true;
  # Qualified release tags are selected and pinned by the Nix-Alpine ledger.
  # Podman image availability is a separate deployment/runtime gate.
  requireLocalImage = name: image:
    assert lib.assertMsg (
      builtins.isString image &&
      (builtins.match ("localhost/fatline/" + name + ":[0-9]{4}[.][0-9]{2}[.][0-9]{2}([.][0-9]+)?") image != null ||
       builtins.match ("localhost/nix-alpine/" + name + ":qualified-[0-9]{4}[.][0-9]{2}[.][0-9]{2}([.][0-9]+)?") image != null)
    ) "${name} must use a Fatline CalVer tag or Nix-Alpine qualified release tag";
    image;
  # Redis is produced by Nix-Alpine, never by Agni's legacy CalVer alias.
  requireRedisImage = image:
    assert lib.assertMsg (
      builtins.isString image &&
      builtins.match "localhost/nix-alpine/redis:qualified-[0-9]{4}[.][0-9]{2}[.][0-9]{2}([.][0-9]+)?" image != null
    ) "Redis requires a Nix-Alpine qualified versioned image reference";
    image;
  service = name: image: ''
    [Unit]
    Description=${profile} ${name}
    Requires=${if useProxy then "fatline-nginx.service" else "fatline-redis.service"}
    After=${if useProxy then "fatline-nginx.service" else "fatline-redis.service"}
    ConditionPathExists=%h/.config/fatline/${name}.env

    [Container]
    Image=${requireLocalImage name image}
    Pull=never
    ContainerName=fatline-${name}
    Network=fatline.network
    EnvironmentFile=%h/.config/fatline/${name}.env
    Environment=FATLINE_SCOPE=${scope}
    ${if name == "logma" then "Environment=LOGMA_BIND_ADDR=0.0.0.0\nEnvironment=REDIS_NETWORK=tcp\nEnvironment=REDIS_URI=${if useProxy then "redis-proxy:6379" else "redis:6379"}" else "Environment=REDIS_URL=redis://${if useProxy then "redis-proxy" else "redis"}:6379"}
    ${if name == "skymill" then "Environment=SKYMILL_SCOPED_PROVIDER=true\nEnvironment=SKYMILL_STREAM=${skymillStream}" else ""}

    [Service]
    Restart=always

    [Install]
    WantedBy=default.target
  '';
  nginxConf = ''
    worker_processes 1;
    pid /tmp/nginx.pid;
    error_log /dev/stderr warn;
    events { worker_connections 128; }
    stream {
      upstream redis_socket { server unix:/run/redis/redis.sock; }
      server {
        listen 6379;
        proxy_pass redis_socket;
        proxy_connect_timeout 5s;
        proxy_timeout 1h;
      }
    }
  '';
  nginxUnit = ''
    [Unit]
    Description=Fatline Redis TCP-to-Unix proxy
    Requires=fatline-redis.service
    After=fatline-redis.service

    [Container]
    Image=${requireLocalImage "nginx" images.nginx}
    Pull=never
    ContainerName=fatline-nginx
    Network=fatline.network
    NetworkAlias=redis-proxy
    ReadOnly=true
    User=65534:65534
    Tmpfs=/tmp:rw,noexec,nosuid,size=4m
    Volume=%h/.config/fatline/nginx/nginx.conf:/etc/nginx/nginx.conf:ro
    Volume=%t/fatline/redis:/run/redis
    NoNewPrivileges=true
    DropCapability=all

    [Service]
    Restart=always

    [Install]
    WantedBy=default.target
  '';
  networkUnit = ''
    [Network]
    NetworkName=fatline
    Internal=true
  '';
  redisConf = ''
    port ${if useProxy then "0" else "6379"}
    unixsocket /run/redis/redis.sock
    unixsocketperm 770
    save ""
    appendonly no
    maxmemory ${toString redis.memoryMiB}mb
    maxmemory-policy noeviction
    aclfile /etc/redis/users.acl
    protected-mode yes
  '';
  redisUnit = ''
    [Unit]
    Description=Fatline shared Redis
    ConditionPathExists=%h/.config/fatline/redis/users.acl

    [Container]
    Image=${requireRedisImage images.redis}
    Pull=never
    ContainerName=fatline-redis
    Network=${if useProxy then "none" else "fatline.network"}
    ReadOnly=true
    Volume=%h/.config/fatline/redis/redis.conf:/etc/redis/redis.conf:ro
    Volume=%h/.config/fatline/redis/users.acl:/etc/redis/users.acl:ro
    Volume=%t/fatline/redis:/run/redis
    # The Redis image entrypoint is redis-server; Exec supplies its config argument.
    Exec=/etc/redis/redis.conf
    NoNewPrivileges=true
    DropCapability=all

    [Service]
    ExecStartPre=/usr/bin/install -d -m 0770 %t/fatline/redis
    Restart=always

    [Install]
    WantedBy=default.target
  '';
  squidConf = ''
    http_port 3128
    cache deny all
    access_log stdio:/dev/stdout
    cache_log /dev/stderr
    acl all src all
    http_access deny all
  '';
  squidUnit = ''
    [Unit]
    Description=Fatline Squid egress proxy

    [Container]
    Image=${requireLocalImage "squid" images.squid}
    Pull=never
    ContainerName=fatline-squid
    Network=fatline.network
    NetworkAlias=squid
    ReadOnly=true
    Tmpfs=/var/cache/squid:rw,noexec,nosuid,size=8m
    Tmpfs=/var/log/squid:rw,noexec,nosuid,size=2m
    Volume=%h/.config/fatline/squid/squid.conf:/etc/squid/squid.conf:ro
    NoNewPrivileges=true
    DropCapability=all

    [Service]
    Restart=always

    [Install]
    WantedBy=default.target
  '';
in assert validScope; assert validMemory; pkgs.runCommand "${profile}-quadlet-composition" { } ''
  mkdir -p "$out/quadlets" "$out/config" "$out/metadata"
  cat > "$out/metadata/components.json" <<'EOF'
${builtins.toJSON (images // { inherit scope skymillStream profile enabled; })}
EOF
${if has "redis" then ''
  cat > "$out/quadlets/fatline-redis.container" <<'EOF'
${redisUnit}
EOF
'' else ""}
${if has "nginx" then ''
  cat > "$out/quadlets/fatline-nginx.container" <<'EOF'
${nginxUnit}
EOF
  cat > "$out/quadlets/fatline.network" <<'EOF'
${networkUnit}
EOF
  cat > "$out/config/nginx.conf" <<'EOF'
${nginxConf}
EOF
'' else if has "redis" then ''
  cat > "$out/quadlets/fatline.network" <<'EOF'
${networkUnit}
EOF
'' else ""}
${if has "logma" then ''
  cat > "$out/quadlets/fatline-logma.container" <<'EOF'
${service "logma" images.logma}
EOF
'' else ""}
${if has "skymill" then ''
  cat > "$out/quadlets/fatline-skymill.container" <<'EOF'
${service "skymill" images.skymill}
EOF
'' else ""}
${if has "squid" then ''
  cat > "$out/quadlets/fatline-squid.container" <<'EOF'
${squidUnit}
EOF
'' else ""}
${if has "redis" then ''
  cat > "$out/config/redis.conf" <<'EOF'
${redisConf}
EOF
'' else ""}
${if has "squid" then ''
  cat > "$out/config/squid.conf" <<'EOF'
${squidConf}
EOF
'' else ""}
${if has "redis" then ''
  grep -qx 'Pull=never' "$out/quadlets/fatline-redis.container"
'' else ""}
${if has "nginx" then ''
  grep -q 'proxy_pass redis_socket;' "$out/config/nginx.conf"
  grep -qx 'Internal=true' "$out/quadlets/fatline.network"
  grep -qx 'port 0' "$out/config/redis.conf"
'' else if has "redis" then ''
  grep -qx 'Internal=true' "$out/quadlets/fatline.network"
  grep -qx 'port 6379' "$out/config/redis.conf"
'' else ""}
${if has "redis" then ''
  grep -qx 'maxmemory 40mb' "$out/config/redis.conf"
  grep -qx 'maxmemory-policy noeviction' "$out/config/redis.conf"
  grep -qx 'aclfile /etc/redis/users.acl' "$out/config/redis.conf"
'' else ""}
${lib.concatStringsSep "\n" (map (provider:
  if has provider then ''
    grep -qx 'Pull=never' "$out/quadlets/fatline-${provider}.container"
    ! grep -q 'Volume=.*fatline/redis' "$out/quadlets/fatline-${provider}.container"
    grep -qx 'Network=fatline.network' "$out/quadlets/fatline-${provider}.container"
    grep -qx 'Requires=fatline-${if useProxy then "nginx" else "redis"}.service' "$out/quadlets/fatline-${provider}.container"
    grep -qx 'After=fatline-${if useProxy then "nginx" else "redis"}.service' "$out/quadlets/fatline-${provider}.container"
    grep -qx 'Environment=FATLINE_SCOPE=${scope}' "$out/quadlets/fatline-${provider}.container"
  '' else "") [ "logma" "skymill" ])}
${if has "skymill" then ''
  grep -qx 'Environment=SKYMILL_SCOPED_PROVIDER=true' "$out/quadlets/fatline-skymill.container"
  grep -qx 'Environment=SKYMILL_STREAM=${skymillStream}' "$out/quadlets/fatline-skymill.container"
'' else ""}
${if has "logma" then ''
  grep -qx 'Environment=REDIS_NETWORK=tcp' "$out/quadlets/fatline-logma.container"
  grep -qx 'Environment=LOGMA_BIND_ADDR=0.0.0.0' "$out/quadlets/fatline-logma.container"
'' else ""}
${if has "logma" && useProxy then ''
  grep -qx 'Environment=REDIS_URI=redis-proxy:6379' "$out/quadlets/fatline-logma.container"
'' else ""}
${if has "skymill" && useProxy then ''
  grep -qx 'Environment=REDIS_URL=redis://redis-proxy:6379' "$out/quadlets/fatline-skymill.container"
'' else ""}
${if has "squid" then ''
  grep -qx 'Pull=never' "$out/quadlets/fatline-squid.container"
  grep -qx 'Network=fatline.network' "$out/quadlets/fatline-squid.container"
  grep -qx 'ReadOnly=true' "$out/quadlets/fatline-squid.container"
  grep -qx 'http_access deny all' "$out/config/squid.conf"
'' else ""}
''
