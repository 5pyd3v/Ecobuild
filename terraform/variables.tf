variable "aws_region" {
  description = "AWS region (deploy.sh uses CloudShell's region automatically)"
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  description = "Prefix for all resource names"
  type        = string
  default     = "ecobuild"
}

variable "repo_url" {
  description = "Git repository the CI server clones and Jenkins builds (must contain this DevOps setup)"
  type        = string
  default     = "https://github.com/5pyd3v/Ecobuild.git"
}

variable "repo_branch" {
  type    = string
  default = "main"
}

variable "app_instance_type" {
  type    = string
  default = "m7i-flex.large"
}

variable "ci_instance_type" {
  type    = string
  default = "m7i-flex.large"
}

variable "monitoring_instance_type" {
  type    = string
  default = "t3.small"
}

variable "admin_cidr" {
  description = "Who may open SonarQube, Grafana and Prometheus. Default: anyone (all are password-protected). Use x.x.x.x/32 to restrict."
  type        = string
  default     = "0.0.0.0/0"
}
