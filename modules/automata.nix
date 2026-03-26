{ config, lib, pkgs, ... }:

{
  # Basic system config
  boot.loader.grub.configurationLimit = 5;
  i18n.defaultLocale = "en_US.UTF-8";
  time.timeZone = "UTC";

  # Enable k3s single node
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

  # Environment packages
  environment.systemPackages = with pkgs; [
    git
    curl
    wget
    vim
    kubectl
    helm
    htop
    tree
    openssl
  ];

  # Create directories
  systemd.tmpfiles.rules = [
    "d /var/lib/automata 0755 root root -"
    "d /var/lib/automata-helm 0755 root root -"
  ];

  # Systemd service to deploy Automata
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
      set -e
      export PATH="/usr/local/bin:${pkgs.openssl.bin}/bin:${pkgs.kubectl}/bin:$PATH"

      NODE_IP=$(ip route get 1 2>/dev/null | head -1 | cut -d' ' -f7 || echo "127.0.0.1")
      NIPIO_HOST="automata.''${NODE_IP}.nip.io"

      SECRET_KEY_BASE=$(openssl rand -hex 48)
      ADMIN_PASSWORD="automata-admin-$(openssl rand -hex 16)"
      MATRIX_PASSWORD="automata-matrix-$(openssl rand -hex 16)"

      for i in {1..30}; do
        if kubectl get nodes 2>/dev/null | grep -q "Ready"; then
          break
        fi
        sleep 2
      done

      kubectl create namespace automata --dry-run=client -o yaml | kubectl apply -f - 2>/dev/null || true
      kubectl create namespace cert-manager --dry-run=client -o yaml | kubectl apply -f - 2>/dev/null || true

      if ! helm list -n cert-manager 2>/dev/null | grep -q cert-manager; then
        helm repo add jetstack https://charts.jetstack.io 2>/dev/null || true
        helm repo update 2>/dev/null || true
        helm upgrade --install cert-manager jetstack/cert-manager \
          --namespace cert-manager \
          --create-namespace \
          --set installCRDs=true \
          --wait --timeout 300s 2>/dev/null || true
      fi

      helm repo add bitnami https://charts.bitnami.com/bitnami 2>/dev/null || true
      helm repo update 2>/dev/null || true

      if ! helm list -n automata 2>/dev/null | grep -q postgresql; then
        helm upgrade --install postgresql bitnami/postgresql \
          --namespace automata \
          --create-namespace \
          --set auth.username=postgres \
          --set auth.password=postgres \
          --set auth.database=automata \
          --wait --timeout 300s 2>/dev/null || true
      fi

      kubectl wait --for=condition=Ready pod -l app.kubernetes.io/name=postgresql -n automata --timeout=120s 2>/dev/null || true

      kubectl apply -f - <<'TEMPORAL' 2>/dev/null || true
apiVersion: apps/v1
kind: Deployment
metadata:
  name: temporal
  namespace: automata
spec:
  replicas: 1
  selector:
    matchLabels:
      app: temporal
  template:
    metadata:
      labels:
        app: temporal
    spec:
      containers:
      - name: temporal
        image: temporalio/auto-setup:1.26.2
        env:
        - name: DB
          value: postgres12
        - name: DB_PORT
          value: "5432"
        - name: POSTGRES_USER
          value: postgres
        - name: POSTGRES_PWD
          value: postgres
        - name: POSTGRES_SEEDS
          value: postgresql
        ports:
        - containerPort: 7233
          name: grpc
---
apiVersion: v1
kind: Service
metadata:
  name: temporal
  namespace: automata
spec:
  selector:
    app: temporal
  ports:
  - port: 7233
    targetPort: 7233
    name: grpc
TEMPORAL

      kubectl wait --for=condition=Ready pod -l app=temporal -n automata --timeout=300s 2>/dev/null || true

      AUTOMATA_CHART="/etc/automata/source/deploy/k8s"
      if [ -d "$AUTOMATA_CHART" ]; then
        helm dependency build "$AUTOMATA_CHART" 2>/dev/null || true
        
        helm upgrade --install automata "$AUTOMATA_CHART" \
          --namespace automata \
          --create-namespace \
          --set image.repository=docker.io/library/automata \
          --set image.tag=local \
          --set env.PHX_HOST="$NIPIO_HOST" \
          --set env.SECRET_KEY_BASE="$SECRET_KEY_BASE" \
          --set env.DATABASE_URL="ecto://postgres:postgres@postgresql.automata.svc.cluster.local:5432/automata" \
          --set env.TEMPORAL_ADDRESS="temporal.automata.svc.cluster.local:7233" \
          --set env.PORT="80" \
          --set env.AUTOMATA_WEB_ADMIN_PASSWORD="$ADMIN_PASSWORD" \
          --set env.MATRIX_ADMIN_PASSWORD="$MATRIX_PASSWORD" \
          --set ingress.enabled=true \
          --set ingress.className=traefik \
          --set ingress.hosts[0].host="$NIPIO_HOST" \
          --set ingress.hosts[0].paths[0].path="/" \
          --set ingress.hosts[0].paths[0].pathType=ImplementationSpecific \
          --set service.type=NodePort \
          --set service.port=80 \
          --set service.targetPort=80 \
          --set tailscale.enabled=false \
          --set tailscale-operator.enabled=false \
          --wait --timeout 600s 2>/dev/null || true
        
        echo "Automata deployed at https://$NIPIO_HOST"
        echo "Admin Password: $ADMIN_PASSWORD" | tee /var/log/automata-deploy.log
      fi
    '';
  };
}
