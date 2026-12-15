$ErrorActionPreference = "Stop"

Write-Host "[1/5] Creating Kind clusters (hub-cluster & prod-cluster)..." -ForegroundColor Cyan
kind create cluster --name hub-cluster
kind create cluster --name prod-cluster

Write-Host "[2/5] Installing ArgoCD on hub-cluster..." -ForegroundColor Cyan
kubectl --context kind-hub-cluster create namespace argocd
kubectl --context kind-hub-cluster apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl --context kind-hub-cluster wait --for=condition=Ready pods --all -n argocd --timeout=300s

Write-Host "[3/5] Configuring RBAC service account on prod-cluster..." -ForegroundColor Cyan
kubectl --context kind-prod-cluster create serviceaccount argocd-manager -n kube-system --dry-run=client -o yaml | kubectl --context kind-prod-cluster apply -f -
kubectl --context kind-prod-cluster create clusterrolebinding argocd-manager-role --clusterrole=cluster-admin --serviceaccount=kube-system:argocd-manager --dry-run=client -o yaml | kubectl --context kind-prod-cluster apply -f -

@"
apiVersion: v1
kind: Secret
metadata:
  name: argocd-manager-token
  namespace: kube-system
  annotations:
    kubernetes.io/service-account.name: argocd-manager
type: kubernetes.io/service-account-token
"@ | kubectl --context kind-prod-cluster apply -f -

Start-Sleep -Seconds 3

Write-Host "[4/5] Registering prod-cluster into ArgoCD via Docker bridge IP..." -ForegroundColor Cyan
$prodIP = docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' prod-cluster-control-plane
$tokenB64 = kubectl --context kind-prod-cluster get secret argocd-manager-token -n kube-system -o jsonpath="{.data.token}"
$token = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($tokenB64))
$caData = kubectl --context kind-prod-cluster get secret argocd-manager-token -n kube-system -o jsonpath="{.data['ca\.crt']}"

@"
apiVersion: v1
kind: Secret
metadata:
  name: prod-cluster-secret
  namespace: argocd
  labels:
    argocd.argoproj.io/secret-type: cluster
    env: production
stringData:
  name: prod-cluster
  server: https://$($prodIP):6443
  config: |
    {
      "bearerToken": "$token",
      "tlsClientConfig": {
        "insecure": false,
        "caData": "$caData"
      }
    }
"@ | kubectl --context kind-hub-cluster apply -f -

Write-Host "[5/5] Done! Apply argocd/applicationset.yaml to begin GitOps sync." -ForegroundColor Green