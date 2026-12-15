Write-Host "Deleting Kind clusters..." -ForegroundColor Yellow
kind delete cluster --name hub-cluster
kind delete cluster --name prod-cluster

Get-Process kubectl -ErrorAction SilentlyContinue | Stop-Process -Force
Write-Host "Cleanup complete." -ForegroundColor Green