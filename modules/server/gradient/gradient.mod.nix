{
  config,
  lib,
  options,
  pkgs,

  inputs,
  private,
  ...
}:
let
  cfg = config.paul.gradient;
  vars = config.clan.core.vars.generators;

  # Built with Gradient's own nixpkgs, so that they can be substituted from public.gradient.ci
  gradientPackages = inputs.gradient.packages.${pkgs.stdenv.hostPlatform.system};

  port = 19118;
  domain = private.domains.gradient;

  dataDir = "/var/lib/gradient";
  workerDir = "/var/lib/gradient-worker";

  username = "paulmiro";

  # The IDs are part of the webhook URL: https://<domain>/api/v1/hooks/<id>
  projects = {
    public.forgejoConnectionId = "bde06a4e-07e6-4047-b6fe-ed821e7206bb";
    private.forgejoConnectionId = "8f57ef30-8174-4cdc-8c09-65b3928f3f85";
  };

  caches = [
    "main"
    "private"
  ];
in
{
  imports = [
    inputs.gradient.nixosModules.default
  ];

  options.paul.gradient = {
    enable = lib.mkEnableOption "Gradient server and worker";

    githubApp = {
      enable = lib.mkEnableOption "GitHub App, has to be registered from the admin page first";
      id = lib.mkOption {
        type = lib.types.ints.positive;
        description = "App ID from the settings page of the GitHub App";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.gradient = {
      enable = true;
      inherit domain port;

      packages = {
        server = gradientPackages.gradient;
        frontend = gradientPackages.gradient-frontend;
      };

      secrets = {
        jwtFile = vars.gradient-secrets.files.jwt.path;
        cryptFile = vars.gradient-secrets.files.crypt.path;
      };

      postgres = {
        enable = true;
        sharedBuffers = "2GB";
        effectiveCacheSize = "8GB";
        workMem = "32MB";
      };

      oidc = {
        enable = true;
        required = true;
        clientId = "gradient";
        clientSecretFile = vars.gradient.files.oidc-client-secret.path;
        discoveryUrl = "https://${private.domains.kanidm}/oauth2/openid/gradient";
      };

      permissions = {
        createProject = "everyone";
        createCache = "everyone";
        createTeam = "everyone";
      };
      grantLocalWorkerToNewProjects = true;

      email = {
        enable = true;
        smtp = {
          host = "smtp.tem.scaleway.com";
          port = 2465;
          username = "225369c0-b5fe-4de6-ab42-6c234818fa60"; # scaleway project id
          passwordFile = vars.gradient.files.smtp-password.path;
        };
        from.address = "noreply@${domain}";
      };

      githubApp = lib.mkIf cfg.githubApp.enable {
        enable = true;
        inherit (cfg.githubApp) id;
        privateKeyFile = vars.gradient-github-app.files.private-key.path;
        webhookSecretFile = vars.gradient-github-app.files.webhook-secret.path;
      };

      cache.maxStorageGb = 4000;

      reverseProxy.nginx = {
        manageTls = false;
        useACMEHost = domain;
      };

      worker = {
        enable = true;
        packages.gradient = gradientPackages.gradient;

        system.architectures = [
          "x86_64-linux"
          "i686-linux"
        ]
        ++ config.boot.binfmt.emulatedSystems;

        build = {
          maxConcurrent = 8;
          maxCores = 10;
          metrics = true;
        };

        eval = {
          forkWorkers = 6;
          maxMemory = 16 * 1024;
        };

        capabilities.exec = true;
        exec = {
          image = inputs.gradient.lib.mkWorkerImage {
            system = pkgs.stdenv.hostPlatform.system;
            modules = [ ];
          };
          guestCpus = 8;
          guestMemoryMb = 16 * 1024;
          guestDiskMb = 100 * 1024;
          subnet.v4 = "10.233.0.0/16";
          allow.network = true;
          defaults.network = false;
        };
      };

      state = {
        users.${username} = {
          email = private.emails.personal;
          superuser = true;
        };

        workers.local.enable_exec = true;

        projects = lib.mapAttrs (name: _: {
          public = name == "public";
          private_key_file = vars."gradient-project-${name}".files.ssh-key.path;
          # Not for the public project, because its builds end up in the public cache
          git_https_credentials = lib.optional (name == "private") {
            host = private.domains.forgejo;
            username = "gradient";
            password_file = vars.gradient.files.forgejo-token.path;
          };
          teams = [
            {
              team = "server";
              users = false;
              workers = true;
            }
          ];
          created_by = username;
        }) projects;

        caches =
          lib.mapAttrs
            (
              name: cache:
              cache
              // {
                # clients can fetch these paths from the upstream caches directly
                pull_through = false;
                signing_key_file = vars."gradient-cache-${name}".files.signing-key.path;
                created_by = username;
              }
            )
            {
              main = {
                public = true;
                projects = [
                  "public"
                  {
                    name = "private";
                    mode = "ReadOnly";
                  }
                ];
              };
              private.projects = [ "private" ];
            };

        git_host_connections = lib.mapAttrs' (
          name: project:
          lib.nameValuePair "forgejo-${name}" {
            name = "forgejo";
            id = project.forgejoConnectionId;
            owner = "project/${name}";
            git_host_type = "forgejo";
            base_url = "https://${private.domains.forgejo}";
            reports_status = true;
            secret_file = vars."gradient-project-${name}".files.webhook-secret.path;
            access_token_file = vars.gradient.files.forgejo-token.path;
            created_by = username;
          }
        ) projects;
      };
    };

    ### THIS OVERRIDES `nix.package = pkgs.nixVersions.stable` FROM nix.mod.nix ###
    # Gradient's fork of Nix is needed for the memory, disk and OOM metrics of builds.
    nix.package = lib.mkForce gradientPackages.gradient-nix;

    nix.settings = {
      substituters = [ "https://public.gradient.ci/cache/main" ];
      trusted-public-keys = [
        "public.gradient.ci-main:qmxRE+saUvhNa3jqaCMWje+feVU77TjABchZrPGf7A8="
      ];
    };

    zramSwap.enable = true;

    paul.postgres.enable = true;
    services.postgresql.package = pkgs.postgresql_18;

    security.acme.certs.${domain} = {
      inherit domain;
      group = "nginx";
      dnsProvider = "cloudflare";
      environmentFile = vars.cloudflare-dyndns.files.env.path;
    };

    services.nginx.checkConfig.skips = options.services.nginx.checkConfig.skips.default ++ [
      # Gradient only wants X-Forwarded-For and drops the other recommended headers on purpose
      "proxy_set_header_redefinition"
    ];

    services.nginx.virtualHosts.${domain} = {
      # Only reachable through tailscale, gradient-proxy.mod.nix handles everything else.
      # nginx still binds to the wildcard address, so this works before tailscale is up.
      listenAddresses = [ private.tailscale_ips.turing ];
      extraConfig = ''
        set_real_ip_from ${private.tailscale_ips.morse};
        real_ip_header X-Forwarded-For;
      '';
    };

    clan.core.vars.generators = {
      gradient = {
        prompts.oidc-client-secret.description = "Gradient OIDC Client Secret (kanidm)";
        prompts.oidc-client-secret.type = "hidden";
        prompts.oidc-client-secret.persist = true;

        prompts.smtp-password.description = "Gradient SMTP Password (Scaleway TEM)";
        prompts.smtp-password.type = "hidden";
        prompts.smtp-password.persist = true;

        prompts.forgejo-token.description = "Forgejo access token of the gradient bot account";
        prompts.forgejo-token.type = "hidden";
        prompts.forgejo-token.persist = true;
      };

      # Separate from the prompts: a new crypt key makes all secrets in the database unreadable
      gradient-secrets = {
        files.jwt.secret = true;
        files.crypt.secret = true;
        runtimeInputs = [ pkgs.openssl ];
        script = ''
          openssl rand -base64 48 > $out/jwt
          openssl rand -base64 48 > $out/crypt
        '';
      };

      gradient-github-app = lib.mkIf cfg.githubApp.enable {
        prompts.private-key.description = "GitHub App private key (PEM)";
        prompts.private-key.type = "multiline-hidden";
        prompts.private-key.persist = true;

        prompts.webhook-secret.description = "GitHub App webhook secret";
        prompts.webhook-secret.type = "hidden";
        prompts.webhook-secret.persist = true;
      };
    }
    // lib.mapAttrs' (
      name: _:
      lib.nameValuePair "gradient-project-${name}" {
        files.ssh-key.secret = true;
        files."ssh-key.pub".secret = false;
        files.webhook-secret.secret = true;
        runtimeInputs = [
          pkgs.openssh
          pkgs.openssl
        ];
        script = ''
          ssh-keygen -t ed25519 -N "" -C "gradient-${name}" -f $out/ssh-key
          openssl rand -hex 32 > $out/webhook-secret
        '';
      }
    ) projects
    // lib.genAttrs' caches (
      name:
      lib.nameValuePair "gradient-cache-${name}" {
        files.signing-key.secret = true;
        files.public-key.secret = false;
        runtimeInputs = [ pkgs.nix ];
        # Gradient wants the key without the "name:" prefix
        script = ''
          nix-store --generate-binary-cache-key "${domain}-${name}" key $out/public-key
          cut -d: -f2 key > $out/signing-key
        '';
      }
    );

    disko.devices.zpool = {
      tank.datasets."gradient" = {
        type = "zfs_fs";
        mountpoint = dataDir;
        options.mountpoint = dataDir;
        options."com.sun:auto-snapshot" = "false";
        options.recordsize = "1M";
      };
      blitz.datasets."apps/gradient-worker" = {
        type = "zfs_fs";
        mountpoint = workerDir;
        options.mountpoint = workerDir;
        options."com.sun:auto-snapshot" = "false";
      };
      # the daily dump gets backed up instead
      blitz.datasets."apps/postgres" = {
        type = "zfs_fs";
        mountpoint = "/var/lib/postgresql";
        options.mountpoint = "/var/lib/postgresql";
        options."com.sun:auto-snapshot" = "false";
        options.recordsize = "16K";
      };
    };
  };
}
