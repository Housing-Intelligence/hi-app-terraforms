resource "aws_security_group" "ssm_vpc_endpoints" {
  name        = "${var.workspace}-ssm-endpoints"
  description = "Allow HTTPS access to private AWS service VPC endpoints"
  vpc_id      = var.vpc_id

  ingress {
    description     = "HTTPS from Kubernetes nodes"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.kubernetes.id]
  }

  egress = []

  tags = {
    Name        = "${var.workspace}-ssm-endpoints"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

resource "aws_vpc_endpoint" "ssm_ecr" {
  for_each = toset(["ssm", "ssmmessages", "ec2messages", "ecr.api", "ecr.dkr"])

  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [local.private_subnet_id]
  security_group_ids  = [aws_security_group.ssm_vpc_endpoints.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.workspace}-${each.value}-endpoint"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}
