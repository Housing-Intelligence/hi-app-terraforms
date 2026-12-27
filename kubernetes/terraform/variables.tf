variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "eu-west-1"
}

variable "ami_id" {
  description = "Kubernetes base AMI ID built by Packer"
  type        = string
}

variable "vpc_id" {
  description = "Existing VPC ID"
  type        = string
}

variable "private_subnet_ids" {
  description = "Legacy subnet IDs injected by shared CICD; Kubernetes instances use private subnet A by Name"
  type        = list(string)
  default     = []
}

variable "public_subnet_ids" {
  description = "Subnet IDs injected by shared CICD; unused by Kubernetes"
  type        = list(string)
  default     = []
}

variable "workspace" {
  description = "Unique deployment name used in Kubernetes resource names"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9-]{0,62}$", var.workspace))
    error_message = "workspace must start with a letter or digit and contain only letters, digits, or hyphens (maximum 63 characters)."
  }
}

variable "cluster_id" {
  description = "Unique Kubernetes cluster ID"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", var.cluster_id))
    error_message = "cluster_id must be a lowercase DNS-compatible name of at most 63 characters."
  }
}

variable "join_parameter_name" {
  description = "Secure Systems Manager parameter containing the worker join command"
  type        = string

  validation {
    condition = can(regex(
      "^/kubernetes/(dev|prod)/[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?/join-command$",
      var.join_parameter_name
    ))
    error_message = "join_parameter_name must use /kubernetes/<environment>/<cluster-id>/join-command."
  }
}

variable "pod_cidr" {
  description = "Kubernetes Pod network CIDR"
  type        = string
  default     = "192.168.0.0/16"

  validation {
    condition     = can(cidrhost(var.pod_cidr, 0))
    error_message = "pod_cidr must be a valid CIDR range."
  }
}

variable "calico_manifest_path" {
  description = "Path to the Calico manifest baked into the Kubernetes AMI"
  type        = string
  default     = "/opt/kubernetes/calico.yaml"
}

variable "worker_count" {
  description = "Number of Kubernetes workers (1 or 2)"
  type        = number
  default     = 1

  validation {
    condition     = contains([1, 2], var.worker_count)
    error_message = "worker_count must be either 1 or 2."
  }
}

variable "control_plane_instance_type" {
  description = "Control Plane EC2 instance type"
  type        = string
  default     = "c7i-flex.large"
}

variable "worker_instance_type" {
  description = "Worker EC2 instance type"
  type        = string
  default     = "c7i-flex.large"
}

variable "root_volume_size" {
  description = "EC2 root EBS volume size in GiB"
  type        = number
  default     = 30
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "k8s_manifest_bucket" {
  type    = string
  default = "housing-intelligence-k8s-manifests"
}

variable "k8s_manifest_path" {
  type    = string
  default = "dev-latest"
}