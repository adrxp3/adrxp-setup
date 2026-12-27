#!/bin/bash
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml PATH=$PATH:/var/lib/rancher/rke2/bin
V=3.0.6
NS=cattle-ui-plugin-system

# Elemental operator
for c in elemental-operator-crds elemental-operator; do
kubectl apply -f - <<EOF
apiVersion: helm.cattle.io/v1
kind: HelmChart
metadata: {name: $c, namespace: kube-system}
spec:
  chart: oci://registry.suse.com/rancher/$c-chart
  targetNamespace: cattle-elemental-system
  createNamespace: true
EOF
done

# UI web server, one pod per node
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: DaemonSet
metadata: {name: elemental-plugin-ds, namespace: $NS}
spec:
  selector:
    matchLabels: {app: elemental-plugin}
  template:
    metadata:
      labels: {app: elemental-plugin}
    spec:
      tolerations:
      - operator: Exists
      initContainers:
      - name: fetch
        image: alpine:3.22
        command:
        - sh
        - -ec
        - |
          wget -O /tmp/ui.zip https://github.com/adrxp3/adrxp-setup/raw/main/elemental-$V.zip
          unzip -q /tmp/ui.zip -d /tmp
          mkdir -p /web/plugin
          cp -r /tmp/dist-pkg/elemental-$V/. /web/plugin/
          cd /web && find plugin -type f > files.txt
        volumeMounts:
        - {name: web, mountPath: /web}
      containers:
      - name: nginx
        image: nginx:alpine
        volumeMounts:
        - {name: web, mountPath: /usr/share/nginx/html}
      volumes:
      - name: web
        emptyDir: {}
---
apiVersion: v1
kind: Service
metadata: {name: elemental-plugin, namespace: $NS}
spec:
  selector: {app: elemental-plugin}
  ports: [{port: 80}]
EOF
kubectl -n $NS rollout status ds/elemental-plugin-ds --timeout=600s
kubectl -n $NS delete deploy elemental-plugin --ignore-not-found

kubectl apply -f - <<EOF
apiVersion: catalog.cattle.io/v1
kind: UIPlugin
metadata: {name: elemental, namespace: $NS}
spec:
  plugin:
    name: elemental
    version: "$V"
    endpoint: http://elemental-plugin.$NS.svc
    metadata:
      catalog.cattle.io/ui-extensions-version: ">= 3.0.0 < 4.0.0"
      catalog.cattle.io/rancher-version: ">= 2.10.0-0"
EOF
echo "Done. Hard refresh Rancher."
