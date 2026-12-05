#!/bin/bash
set -euo pipefail

# Detect pod and service CIDRs from local RKE2 config
POD_CIDR=$(cat /etc/rancher/rke2/config.yaml 2>/dev/null | grep 'cluster-cidr' | awk '{print $2}' | tr -d '"' || echo "10.42.0.0/16")
SVC_CIDR=$(cat /etc/rancher/rke2/config.yaml 2>/dev/null | grep 'service-cidr' | awk '{print $2}' | tr -d '"' || echo "10.43.0.0/16")

# All cluster CIDRs (add new clusters here)
ALL_CIDRS="10.42.0.0/16 10.43.0.0/16 10.52.0.0/16 10.53.0.0/16 10.62.0.0/16 10.63.0.0/16"

tee /usr/local/sbin/k8s-tailscale-routing.sh > /dev/null <<EOF
#!/bin/bash
sleep 5
for cidr in $ALL_CIDRS; do
  ip rule del from \$cidr lookup 52 priority 5200 2>/dev/null || true
  ip rule add from \$cidr lookup 52 priority 5200
done
iptables -C FORWARD -i cali+ -o tailscale0 -j ACCEPT 2>/dev/null || iptables -I FORWARD -i cali+ -o tailscale0 -j ACCEPT
iptables -C FORWARD -i tailscale0 -o cali+ -j ACCEPT 2>/dev/null || iptables -I FORWARD -i tailscale0 -o cali+ -j ACCEPT
iptables -t nat -C POSTROUTING -o tailscale0 -j MASQUERADE 2>/dev/null || iptables -t nat -I POSTROUTING -o tailscale0 -j MASQUERADE
EOF
chmod +x /usr/local/sbin/k8s-tailscale-routing.sh

tee /etc/systemd/system/k8s-tailscale-routing.service > /dev/null <<EOF
[Unit]
Description=Kubernetes + Tailscale Cross-Cluster Routing
After=tailscaled.service rke2-server.service
Wants=tailscaled.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/k8s-tailscale-routing.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now k8s-tailscale-routing.service
echo "Done: tailscale routing rules applied."
