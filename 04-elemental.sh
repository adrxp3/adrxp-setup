#!/bin/bash
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml PATH=$PATH:/var/lib/rancher/rke2/bin
V=3.0.6
DIR=/opt/elemental-plugin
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

# UI files
apt-get install -y unzip curl
TMP=$(mktemp -d)
curl -fL -o $TMP/ui.zip https://github.com/adrxp3/adrxp-setup/raw/main/elemental-$V.zip
unzip -q $TMP/ui.zip -d $TMP
mkdir -p $DIR/plugin
cp -r $TMP/dist-pkg/elemental-$V/. $DIR/plugin/
(cd $DIR && find plugin -type f > files.txt)

# Web server and Rancher registration
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: elemental-plugin, namespace: $NS}
spec:
  selector:
    matchLabels: {app: elemental-plugin}
  template:
    metadata:
      labels: {app: elemental-plugin}
    spec:
      nodeName: $(hostname | tr A-Z a-z)
      containers:
      - name: nginx
        image: nginx:alpine
        volumeMounts:
        - {name: files, mountPath: /usr/share/nginx/html, readOnly: true}
      volumes:
      - name: files
        hostPath: {path: $DIR}
---
apiVersion: v1
kind: Service
metadata: {name: elemental-plugin, namespace: $NS}
spec:
  selector: {app: elemental-plugin}
  ports: [{port: 80}]
EOF
kubectl -n $NS rollout status deploy/elemental-plugin --timeout=600s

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
