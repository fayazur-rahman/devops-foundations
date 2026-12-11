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