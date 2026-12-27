# EcoBuild DevOps

Three AWS servers built by Terraform and configured by Ansible.

| Server | Runs |
|---|---|
| app | Minikube (3-tier app, port 30080), Docker Compose (port 8080), cAdvisor |
| ci | Jenkins (8080), SonarQube (9000), Trivy, Ansible |
| monitoring | Prometheus (9090), Alertmanager (9093), Grafana (3000) |

Pipeline (`Jenkinsfile`): checkout, static checks, SonarQube, build, Trivy (fails on critical),
Selenium and Playwright tests, push to Amazon ECR, deploy to Kubernetes, smoke tests.
GitHub Actions (`.github/workflows/ci.yml`) runs build, scan and tests on pushes and pull requests.

## Run it (AWS CloudShell)

    git clone https://github.com/5pyd3v/Ecobuild.git && cd Ecobuild
    ./scripts/deploy.sh             # create the servers
    ./scripts/status.sh             # watch the automatic setup
    ./scripts/servers.sh stop       # or: start, status
    terraform -chdir=terraform destroy

Kubernetes demo on the app server: `bash scripts/k8s-demo.sh scale|heal|db`.
