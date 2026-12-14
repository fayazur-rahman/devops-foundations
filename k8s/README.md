# k8s/ — Kubernetes practice cluster (local, kind)

A local cluster for Phase 3: 1 control plane + 2 workers, each a Docker container on this laptop.
Costs nothing; deleted after every session, recreated from `kind-lab.yaml`.

## Needs
- Docker CE, usable without sudo
- kubectl 1.37 (pkgs.k8s.io v1.37 dnf repo; must be within one minor version of the cluster)
- kind v0.33.0 (GitHub release, sha256 checked); it builds Kubernetes v1.37.0

## Use
    kind create cluster --config k8s/kind-lab.yaml    # context kind-lab
    kubectl wait --for=condition=Ready nodes --all --timeout=120s
    kubectl get nodes                                 # 3 x Ready
    kind delete cluster --name lab

The node image is pinned by digest (from the kind v0.33.0 release notes), so every cluster is the same.

## Limits
All nodes share one laptop: each reports the laptop's full CPU and memory, and if the laptop stops, every node stops.
Only reachable from this laptop (API server on 127.0.0.1).

## Manifests
- `pod-hello.yaml`: a bare Pod. Deleted = gone; nothing recreates it. For learning only.
- `web.yaml`: Deployment `web` (nginx, 4 replicas). Change it here, then `kubectl apply -f k8s/web.yaml`
  and `kubectl rollout status deployment/web --timeout=120s` (exit 1 = the new version never got ready).
  Emergency rollback: `kubectl rollout undo deployment/web`, then make this file match again (`kubectl diff -f k8s/web.yaml` exits 0).

  - `web-svc.yaml`: ClusterIP Service `web` → pods `app=web`, port 80. Inside the cluster: `http://web` (same namespace) or `http://web.default`.
- `web-nodeport.yaml`: NodePort Service `web-nodeport` → the same pods, port 30080 on every node's IP (`kubectl get nodes -o wide`).
- `web-config.yaml`: ConfigMap `web-config`. `APP_ENV` reaches the pods as an env var (needs `kubectl rollout restart deployment/web` after a change); `index.html` is mounted as nginx's page (updates by itself within about a minute).

- `web-secret` (Secret, **not in Git**): create it before applying `web.yaml`:
  `kubectl create secret generic web-secret --from-literal=DB_PASSWORD='<value>'`. The pods get it as env `DB_PASSWORD`.
- `web.yaml` also sets requests (50m CPU, 32Mi) and limits (250m, 64Mi), a readiness probe (traffic) and a liveness probe (restart), both HTTP on `/`.
- Rebuild the lab: `kind create cluster --config k8s/kind-lab.yaml`, create `web-secret`, then
  `kubectl apply -f k8s/web-config.yaml -f k8s/web.yaml -f k8s/web-svc.yaml -f k8s/web-nodeport.yaml`.

  - `whoami.yaml`: test app `whoami` (Deployment, 2 pods + Service). It prints back the request it received.
- `ingress.yaml`: Ingress `lab` (class `cloud-provider-kind`): `web.lab.test/whoami` → whoami, `web.lab.test/` → web.
  Needs the controller running on the laptop (it isn't part of the cluster):
  `docker run -d --rm --name cloud-provider-kind --network host --security-opt label=disable -v /var/run/docker.sock:/var/run/docker.sock registry.k8s.io/cloud-provider-kind/cloud-controller-manager:v0.11.1`
  (`label=disable`: SELinux would otherwise block the Docker socket: `no supported container runtime found`.)
  Address: `kubectl get ingress lab`. Test: `curl --resolve web.lab.test:80:<address> http://web.lab.test/`.
  Stop it after `kind delete cluster`: `docker stop cloud-provider-kind`.