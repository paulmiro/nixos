{
  config,
  lib,

  private,
  ...
}:
let
  cfg = config.paul.gradient;
  domain = private.domains.gradient;
in
{
  options.paul.gradient.enableProxy = lib.mkEnableOption "public reverse proxy for Gradient";

  config = lib.mkIf cfg.enableProxy {
    services.nginx.virtualHosts.${domain} = {
      enableACME = true;
      forceSSL = true;
      enableDyndns = true;
      # no geo-ip here, webhooks can come from anywhere
      locations."/" = {
        proxyPass = "https://${private.tailscale_ips.turing}";
        proxyWebsockets = true;
        extraConfig = ''
          proxy_ssl_server_name on;
          proxy_ssl_name ${domain};
          proxy_ssl_verify on;
          proxy_ssl_verify_depth 3;
          proxy_ssl_trusted_certificate ${config.security.pki.caBundle};

          # the limits of the other side apply
          client_max_body_size 0;
          proxy_buffering off;
          proxy_request_buffering off;
          proxy_send_timeout 1d;
          proxy_read_timeout 1d;
        '';
      };
    };

    assertions = [
      {
        assertion = !cfg.enable;
        message = "gradient-proxy must run on a different machine than gradient";
      }
    ];
  };
}
