#!/bin/bash
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run as root"; exit 1; }

apt-get update -y
apt-get install -y curl wireguard-tools

mkdir -p /etc/rancher/rke2 /var/lib/rancher/rke2/server/manifests

cat > /etc/rancher/rke2/config.yaml <<EOF
cni: cilium
secrets-encryption-provider: secretbox
EOF

cat > /var/lib/rancher/rke2/server/manifests/rke2-cilium-config.yaml <<EOF
apiVersion: helm.cattle.io/v1
kind: HelmChartConfig
metadata:
  name: rke2-cilium
  namespace: kube-system
spec:
  valuesContent: |-
    encryption:
      enabled: true
      type: wireguard
EOF

if [ -f /root/rke2.linux-amd64.tar.gz ]; then
    tar xzf /root/rke2.linux-amd64.tar.gz -C /usr/local
    systemctl daemon-reload
else
    curl -sfL https://rke2.io | sh -
fi

systemctl enable --now rke2-server

cat > /etc/profile.d/rke2.sh <<'EOF'
export PATH=$PATH:/var/lib/rancher/rke2/bin
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml
EOF
