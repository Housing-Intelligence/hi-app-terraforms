locals {
  project_name          = "kubernetes"
  vpc_cidr              = "10.0.0.0/16"
  instance_profile_name = "kubernetes-node-profile"
  private_subnet_id     = data.aws_subnet.private_a.id

  common_tags = {
    Project     = local.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

data "aws_subnet" "private_a" {
  filter {
    name   = "tag:Name"
    values = ["hi-${var.environment}-private-subnet-a"]
  }

  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }
}

# --------------------------------
# Control Plane
# --------------------------------

resource "aws_instance" "control_plane" {
  ami           = var.ami_id
  instance_type = var.control_plane_instance_type

  subnet_id = local.private_subnet_id

  vpc_security_group_ids = [
    aws_security_group.kubernetes.id
  ]

  iam_instance_profile = local.instance_profile_name

  depends_on = [
    aws_vpc_endpoint.ssm_ecr
  ]

  associate_public_ip_address = false
  user_data                   = local.control_plane_user_data
  user_data_replace_on_change = true

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = "gp3"

    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint          = "enabled"
    http_tokens            = "required"
    instance_metadata_tags = "enabled"
  }

  tags = merge(local.common_tags, {
    Name              = "${var.workspace}-control-plane"
    Role              = "control-plane"
    K8sManifestBucket = var.k8s_manifest_bucket
    K8sManifestPath   = var.k8s_manifest_path
  })
}

# --------------------------------
# Workers
# --------------------------------

resource "aws_instance" "worker" {
  count = var.worker_count

  ami           = var.ami_id
  instance_type = var.worker_instance_type

  subnet_id = local.private_subnet_id

  vpc_security_group_ids = [
    aws_security_group.kubernetes.id
  ]

  iam_instance_profile = local.instance_profile_name

  depends_on = [
    aws_vpc_endpoint.ssm_ecr
  ]

  associate_public_ip_address = false
  user_data                   = local.worker_user_data
  user_data_replace_on_change = true

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = "gp3"

    encrypted             = true
    delete_on_termination = true

    tags = merge(local.common_tags, {
      Name = "${var.workspace}-worker-${count.index + 1}-root"
    })
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = merge(local.common_tags, {
    Name = "${var.workspace}-worker-${count.index + 1}"
    Role = "worker"
  })
}