output "urls" {
  value = {
    app_kubernetes = "http://${aws_eip.server["app"].public_ip}:30080/"
    app_compose    = "http://${aws_eip.server["app"].public_ip}:8080/"
    jenkins        = "http://${aws_eip.server["ci"].public_ip}:8080/"
    sonarqube      = "http://${aws_eip.server["ci"].public_ip}:9000/"
    grafana        = "http://${aws_eip.server["monitoring"].public_ip}:3000/"
    prometheus     = "http://${aws_eip.server["monitoring"].public_ip}:9090/"
    alertmanager   = "http://${aws_eip.server["monitoring"].public_ip}:9093/"
  }
}

output "server_ips" {
  value = { for k, v in aws_eip.server : k => v.public_ip }
}

output "credentials" {
  sensitive = true
  value = {
    jenkins   = { user = "admin", password = random_password.jenkins.result }
    sonarqube = { user = "admin", password = random_password.sonar_admin.result }
    grafana   = { user = "admin", password = random_password.grafana.result }
  }
}
