{
  config,
  lib,

  private,
  ...
}:
let
  cfg = config.paul.garage;
  ports = import ./ports.nix;

  baseDomains = lib.unique (map (lib.removePrefix "*.") cfg.webProxyDomains);
  wildcardsFor = domain: lib.optional (lib.elem "*.${domain}" cfg.webProxyDomains) "*.${domain}";
in
{
  options.paul.garage = {
    enableWebProxy = lib.mkEnableOption "Garage Web Proxy";
    webProxyDomains = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "example.com"
        "*.example.de"
      ];
    };
  };

  config = lib.mkIf cfg.enableWebProxy {

    security.acme.certs = lib.genAttrs baseDomains (domain: {
      domain = domain;
      extraDomainNames = wildcardsFor domain;
      group = "nginx";
      dnsProvider = "cloudflare";
      environmentFile = config.clan.core.vars.generators.cloudflare-dyndns.files.env.path;
    });

    services.nginx.resolver.addresses = [ "127.0.0.53" ];

    services.nginx.upstreams.garage-web = {
      servers."turing.${private.domains.tailnet}:${toString ports.web}".resolve = true;
      extraConfig = "zone garage-web 64k;";
    };

    services.nginx.virtualHosts = lib.genAttrs baseDomains (domain: {
      serverAliases = wildcardsFor domain;
      enableACME = false;
      useACMEHost = domain;
      forceSSL = true;
      enableDyndns = true;
      locations."/" = {
        proxyPass = "http://garage-web";
        enableGeoIP = true;
      };
    });

    assertions = [
      {
        assertion = !cfg.enable;
        message = "garage-web-proxy must run on a different machine than garage";
      }
    ];
  };
}
