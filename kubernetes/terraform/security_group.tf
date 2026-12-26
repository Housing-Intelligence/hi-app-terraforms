resource "aws_security_group" "kubernetes" {
  name        = "${local.project_name}-${var.environment}-sg"
  description = "Security group for Kubernetes nodes"
  vpc_id      = var.vpc_id

  # Allow communication between Kubernetes nodes.
  ingress {
    description = "Kubernetes node-to-node communication"

    from_port = 0
    to_port   = 0
    protocol  = "-1"

    self = true
  }

  # Kubernetes API Server.
  ingress {
    description = "Kubernetes API Server"

    from_port = 6443
    to_port   = 6443
    protocol  = "tcp"

    cidr_blocks = [local.vpc_cidr]
  }

  # Outbound traffic for NAT and AWS service access.
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${local.project_name}-${var.environment}-sg"
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}