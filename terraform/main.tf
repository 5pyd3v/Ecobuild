# EcoBuild DevOps infrastructure: three servers, built from code.
#   app        : Minikube (3-tier app) and Docker Compose
#   ci         : Jenkins, SonarQube, Trivy, Ansible
#   monitoring : Prometheus, Alertmanager, Grafana (separate from CI/CD)

data "aws_vpc" "default" {
  default = true
}

# Ubuntu 24.04 LTS (Canonical's official AMI)
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ---------------------------------------------------- Generated passwords ---
# Character set avoids $ ' " \ so values are safe in YAML, shell and Jenkins JCasC.
locals {
  safe_special = "!#%*-_=+"
}

resource "random_password" "jenkins" {
  length           = 18
  override_special = local.safe_special
  min_special      = 1
}

resource "random_password" "sonar_admin" { # SonarQube: 12+ chars, upper/lower/digit/symbol
  length           = 20
  override_special = local.safe_special
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2
}

resource "random_password" "sonar_db" {
  length  = 24
  special = false
}

resource "random_password" "mysql" {
  length  = 24
  special = false
}

resource "random_password" "mysql_root" {
  length  = 24
  special = false
}

resource "random_password" "trivy_token" { # shared secret: Trivy client (master) ↔ server (tools)
  length  = 32
  special = false
}

resource "random_password" "grafana" {
  length           = 18
  override_special = local.safe_special
  min_special      = 1
}

# ---------------------------------------------------------------- SSH key ---
# One key for both servers: the master uses it to run Ansible on the tools server,
# and you can use it from CloudShell (./scripts/status.sh).
resource "tls_private_key" "ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "deployer" {
  key_name   = "${var.project_name}-key"
  public_key = tls_private_key.ssh.public_key_openssh
}

resource "local_sensitive_file" "private_key" {
  content         = tls_private_key.ssh.private_key_pem
  filename        = "${path.module}/${var.project_name}-key.pem"
  file_permission = "0600"
}

# -------------------------------------------------------- Security groups ---
locals {
  servers = {
    app        = { type = var.app_instance_type, disk = 30 }
    ci         = { type = var.ci_instance_type, disk = 40 }
    monitoring = { type = var.monitoring_instance_type, disk = 20 }
  }
  public_ports = {
    app        = { web = 80, compose = 8080, kubernetes = 30080 }
    ci         = { jenkins = 8080, sonarqube = 9000 }
    monitoring = { grafana = 3000, prometheus = 9090, alertmanager = 9093 }
  }
  rules = merge([for s, ports in local.public_ports : {
    for name, port in ports : "${s}-${name}" => { server = s, port = port }
  }]...)
  ecr_roles = { app = "AmazonEC2ContainerRegistryReadOnly", ci = "AmazonEC2ContainerRegistryPowerUser" }
}

resource "aws_security_group" "server" {
  for_each    = local.servers
  name        = "${var.project_name}-${each.key}-sg"
  description = "EcoBuild ${each.key} server"
  vpc_id      = data.aws_vpc.default.id
  tags        = { Name = "${var.project_name}-${each.key}-sg" }
}

resource "aws_vpc_security_group_egress_rule" "all" {
  for_each          = local.servers
  security_group_id = aws_security_group.server[each.key].id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  for_each          = local.servers
  security_group_id = aws_security_group.server[each.key].id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "internal" {
  for_each          = local.servers
  security_group_id = aws_security_group.server[each.key].id
  ip_protocol       = "-1"
  cidr_ipv4         = data.aws_vpc.default.cidr_block
}

resource "aws_vpc_security_group_ingress_rule" "web" {
  for_each          = local.rules
  security_group_id = aws_security_group.server[each.value.server].id
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = var.admin_cidr
  description       = each.key
}

# ------------------------------------------------------------- ECR + IAM ---
resource "aws_ecr_repository" "images" {
  for_each     = toset(["ecobuild-frontend", "ecobuild-backend"])
  name         = each.key
  force_delete = true
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "server" {
  for_each           = local.ecr_roles
  name               = "${var.project_name}-${each.key}-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ecr" {
  for_each   = local.ecr_roles
  role       = aws_iam_role.server[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/${each.value}"
}

resource "aws_iam_instance_profile" "server" {
  for_each = local.ecr_roles
  name     = "${var.project_name}-${each.key}-profile"
  role     = aws_iam_role.server[each.key].name
}

# ------------------------------------------------- Elastic IPs + servers ---
resource "aws_eip" "server" {
  for_each = local.servers
  domain   = "vpc"
  tags     = { Name = "${var.project_name}-${each.key}-eip" }
}

resource "aws_instance" "server" {
  for_each               = { for k, v in local.servers : k => v if k != "ci" }
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = each.value.type
  key_name               = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.server[each.key].id]
  iam_instance_profile   = each.key == "app" ? aws_iam_instance_profile.server["app"].name : null

  root_block_device {
    volume_size = each.value.disk
    volume_type = "gp3"
  }

  lifecycle { ignore_changes = [ami] }
  tags = { Name = "${var.project_name}-${each.key}", Role = each.key }
}

resource "aws_eip_association" "server" {
  for_each      = aws_instance.server
  instance_id   = each.value.id
  allocation_id = aws_eip.server[each.key].id
}

# The CI server configures all three servers with Ansible on first boot.
resource "aws_instance" "ci" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = local.servers.ci.type
  key_name               = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.server["ci"].id]
  iam_instance_profile   = aws_iam_instance_profile.server["ci"].name

  root_block_device {
    volume_size = local.servers.ci.disk
    volume_type = "gp3"
  }

  user_data = replace(templatefile("${path.module}/templates/ci-setup.sh.tftpl", {
    repo_url              = var.repo_url
    repo_branch           = var.repo_branch
    private_key           = tls_private_key.ssh.private_key_pem
    app_public_ip         = aws_eip.server["app"].public_ip
    ci_public_ip          = aws_eip.server["ci"].public_ip
    monitoring_public_ip  = aws_eip.server["monitoring"].public_ip
    app_private_ip        = aws_instance.server["app"].private_ip
    monitoring_private_ip = aws_instance.server["monitoring"].private_ip
    ecr_registry          = split("/", aws_ecr_repository.images["ecobuild-frontend"].repository_url)[0]
    aws_region            = var.aws_region
    jenkins_password      = random_password.jenkins.result
    sonar_admin_password  = random_password.sonar_admin.result
    sonar_db_password     = random_password.sonar_db.result
    mysql_password        = random_password.mysql.result
    mysql_root_password   = random_password.mysql_root.result
    grafana_password      = random_password.grafana.result
    trivy_token           = random_password.trivy_token.result
  }), "\r", "")

  lifecycle { ignore_changes = [ami] }
  tags       = { Name = "${var.project_name}-ci", Role = "ci" }
  depends_on = [aws_eip_association.server]
}

resource "aws_eip_association" "ci" {
  instance_id   = aws_instance.ci.id
  allocation_id = aws_eip.server["ci"].id
}
