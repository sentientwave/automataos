{ config, lib, pkgs, ... }:

let
  inherit (lib) escapeShellArg mkDefault mkIf mkOption types;

  cfg = config.sentientwave.automataos;
  adminDomain = if cfg.admin.domain == null then "" else cfg.admin.domain;
  matrixDomain = if cfg.matrix.domain == null then "" else cfg.matrix.domain;
  matrixGroupName = if cfg.groupName == "" then cfg.companyName else cfg.groupName;
  defaultLocalAdminPasswordHash = "$6$qmRe8xgmlDUX063U$KkT0m14yG/uad5DqH3R2A/5csUWE5s.opDwCihOXmK3SM4Qn4dpcxDFsin0XJORHPVAbVaKnI8TpZobIYOmo9.";
in
{
  options.sentientwave.automataos = {
    productName = mkOption {
      type = types.str;
      default = "SentientWave AutomataOS";
      description = "User-facing distribution name used in boot menus and install flows.";
    };

    hostName = mkOption {
      type = types.str;
      default = "automataos";
      description = "Default host name for installed systems.";
    };

    timeZone = mkOption {
      type = types.str;
      default = "UTC";
      description = "Time zone applied to the installed system.";
    };

    sourcePath = mkOption {
      type = types.path;
      description = "Pinned Automata source tree used for deployment assets.";
    };

    companyName = mkOption {
      type = types.str;
      default = "SentientWave";
      description = "Primary company or community name shown by Automata.";
    };

    groupName = mkOption {
      type = types.str;
      default = "";
      description = "Default collaboration group name exposed to Automata.";
    };

    localAdmin = {
      userName = mkOption {
        type = types.str;
        default = "automata";
        description = "Primary local administrator account.";
      };

      password = mkOption {
        type = types.str;
        default = "automata";
        description = "Default password for the local administrator account.";
      };
    };

    admin = {
      password = mkOption {
        type = types.str;
        default = "automata";
        description = "Password used for the Automata admin UI.";
      };

      domain = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Optional custom domain for the Automata admin UI.";
      };

      nodePort = mkOption {
        type = types.port;
        default = 32080;
        description = "Fixed NodePort used for direct-IP access to the admin UI.";
      };
    };

    matrix = {
      enabled = mkOption {
        type = types.bool;
        default = true;
        description = "Whether Matrix integration should be configured.";
      };

      domain = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Optional custom Matrix homeserver domain.";
      };

      adminPassword = mkOption {
        type = types.str;
        default = "automata";
        description = "Password used for the Matrix admin account.";
      };

      nodePort = mkOption {
        type = types.port;
        default = 32008;
        description = "Fixed NodePort used for best-effort direct-IP Matrix access.";
      };
    };
  };

  config = {
    system.nixos.distroName = mkDefault cfg.productName;
    i18n.defaultLocale = mkDefault "en_US.UTF-8";
    networking.hostName = mkDefault cfg.hostName;
    time.timeZone = mkDefault cfg.timeZone;

    users.mutableUsers = false;
    users.users.root.hashedPassword = mkDefault "!";
    users.users.${cfg.localAdmin.userName} = {
      isNormalUser = true;
      description = "${cfg.productName} Administrator";
      extraGroups = [ "wheel" ];
      hashedPassword =
        if cfg.localAdmin.userName == "automata" && cfg.localAdmin.password == "automata" then
          defaultLocalAdminPasswordHash
        else
          throw "Only the default local admin password is supported declaratively right now; keep sentientwave.automataos.localAdmin.password = \"automata\".";
    };

    security.sudo.wheelNeedsPassword = false;

    services.k3s = {
      enable = true;
      role = "server";
      package = pkgs.k3s;
      extraFlags = [
        "--disable traefik"
        "--disable servicelb"
        "--disable metrics-server"
      ];
    };

    environment.etc."automata/source".source = cfg.sourcePath;
    environment.systemPackages = with pkgs; [
      curl
      git
      helm
      htop
      kubectl
      openssl
      tree
      vim
      wget
    ];

    systemd.tmpfiles.rules = [
      "d /var/lib/automata 0755 root root -"
      "d /var/lib/automata-helm 0755 root root -"
    ];

    systemd.services.automata-deploy = {
      wantedBy = [ "multi-user.target" ];
      after = [ "k3s.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        Environment = [
          "KUBECONFIG=/etc/rancher/k3s/k3s.yaml"
          "HELM_HOME=/var/lib/automata-helm"
        ];
      };
      script = ''
        set -euo pipefail
        export PATH="/usr/local/bin:${pkgs.openssl.bin}/bin:${pkgs.kubectl}/bin:${pkgs.gnugrep}/bin:$PATH"

        NODE_IP=$(ip route get 1 2>/dev/null | head -1 | cut -d' ' -f7 || echo "127.0.0.1")
        ADMIN_DOMAIN=${escapeShellArg adminDomain}
        MATRIX_DOMAIN=${escapeShellArg matrixDomain}

        if [ -n "$ADMIN_DOMAIN" ]; then
          ADMIN_HOST="$ADMIN_DOMAIN"
          ADMIN_URL="https://$ADMIN_DOMAIN"
        else
          ADMIN_HOST="$NODE_IP"
          ADMIN_URL="http://$NODE_IP:${toString cfg.admin.nodePort}"
        fi

        if [ -n "$MATRIX_DOMAIN" ]; then
          MATRIX_HOST="$MATRIX_DOMAIN"
          MATRIX_URL="https://$MATRIX_DOMAIN"
        else
          MATRIX_HOST="$NODE_IP"
          MATRIX_URL="http://$NODE_IP:${toString cfg.matrix.nodePort}"
        fi

        for i in $(seq 1 30); do
          if kubectl get nodes 2>/dev/null | grep -q " Ready"; then
            break
          fi
          sleep 2
        done

        kubectl create namespace automata --dry-run=client -o yaml | kubectl apply -f - >/dev/null 2>&1 || true
        kubectl create namespace cert-manager --dry-run=client -o yaml | kubectl apply -f - >/dev/null 2>&1 || true

        if ! helm list -n cert-manager 2>/dev/null | grep -q cert-manager; then
          helm repo add jetstack https://charts.jetstack.io >/dev/null 2>&1 || true
          helm repo update >/dev/null 2>&1 || true
          helm upgrade --install cert-manager jetstack/cert-manager \
            --namespace cert-manager \
            --create-namespace \
            --set installCRDs=true \
            --wait --timeout 300s >/dev/null 2>&1 || true
        fi

        if [ -f /var/lib/automata/automata-local.tar ]; then
          echo "Loading automata image..."
          k3s ctr images import /var/lib/automata/automata-local.tar >/dev/null 2>&1 || true
        fi

        AUTOMATA_CHART="/etc/automata/source/deploy/k8s"
        if [ -d "$AUTOMATA_CHART" ]; then
          helm dependency build "$AUTOMATA_CHART" >/dev/null 2>&1 || true

          helm_args=(
            upgrade --install automata "$AUTOMATA_CHART"
            --namespace automata
            --create-namespace
            --set-string image.repository=docker.io/library/automata
            --set-string image.tag=local
            --set-string env.PHX_HOST="$ADMIN_HOST"
            --set-string env.SECRET_KEY_BASE="$(openssl rand -hex 48)"
            --set-string env.PORT=80
            --set-string env.AUTOMATA_COMMUNITY_NAME=${escapeShellArg cfg.companyName}
            --set-string env.AUTOMATA_WEB_ADMIN_PASSWORD=${escapeShellArg cfg.admin.password}
            --set-string env.MATRIX_ADMIN_PASSWORD=${escapeShellArg cfg.matrix.adminPassword}
            --set-string env.COMPANY_NAME=${escapeShellArg cfg.companyName}
            --set-string env.GROUP_NAME=${escapeShellArg matrixGroupName}
            --set-string env.MATRIX_SERVER_NAME="$MATRIX_HOST"
            --set-string env.MATRIX_HOMESERVER_DOMAIN="$MATRIX_HOST"
            --set postgresql.enabled=true
            --set-string postgresql.auth.username=postgres
            --set-string postgresql.auth.password=postgres
            --set matrix.enabled=${if cfg.matrix.enabled then "true" else "false"}
            --set-string matrix.serverName="$MATRIX_HOST"
            --set-string matrix.adminPassword=${escapeShellArg cfg.matrix.adminPassword}
            --set temporal.enabled=true
            --set-string service.type=NodePort
            --set service.port=80
            --set service.targetPort=80
            --set tailscale.enabled=false
            --set tailscale-operator.enabled=false
            --wait --timeout 600s
          )

          if [ -n "$ADMIN_DOMAIN" ]; then
            helm_args+=(
              --set ingress.enabled=true
              --set-string ingress.className=traefik
              --set-string ingress.hosts[0].host="$ADMIN_DOMAIN"
              --set-string ingress.hosts[0].paths[0].path=/
              --set-string ingress.hosts[0].paths[0].pathType=ImplementationSpecific
              --set-string ingress.tls[0].secretName=automata-tls
              --set-string ingress.tls[0].hosts[0]="$ADMIN_DOMAIN"
            )
          else
            helm_args+=( --set ingress.enabled=false )
          fi

          helm "''${helm_args[@]}" >/dev/null 2>&1 || true

          kubectl patch service automata -n automata --type merge -p '{"spec":{"type":"NodePort","ports":[{"name":"http","port":80,"protocol":"TCP","targetPort":"http","nodePort":${toString cfg.admin.nodePort}}]}}' >/dev/null 2>&1 || true

          matrix_service=$(
            kubectl get svc -n automata -o name 2>/dev/null \
              | ${pkgs.gnugrep}/bin/grep -E 'matrix|synapse' \
              | head -n 1 \
              | cut -d/ -f2 \
              || true
          )
          if [ -n "$matrix_service" ]; then
            kubectl patch service "$matrix_service" -n automata --type merge -p '{"spec":{"type":"NodePort","ports":[{"nodePort":${toString cfg.matrix.nodePort}}]}}' >/dev/null 2>&1 || true
          fi

          {
            echo "${cfg.productName} deployed"
            echo "Admin URL: $ADMIN_URL"
            echo "Admin Password: ${cfg.admin.password}"
            echo "Company Name: ${cfg.companyName}"
            echo "Group Name: ${matrixGroupName}"
            if [ "${if cfg.matrix.enabled then "1" else "0"}" = "1" ]; then
              echo "Matrix URL: $MATRIX_URL"
              echo "Matrix Homeserver Domain: $MATRIX_HOST"
              echo "Matrix Password: ${cfg.matrix.adminPassword}"
            fi
          } | tee /var/log/automata-deploy.log
        fi
      '';
    };
  };
}
