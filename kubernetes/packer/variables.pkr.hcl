variable "aws_region" {
  type = string
}

variable "ami_name" {
  type    = string
  default = "kubernetes-base"
}

variable "subnet_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.small"
}

variable "kubernetes_minor_version" {
  type    = string
  default = "1.34"
}

variable "calico_version" {
  type    = string
  default = "3.30.3"
}

variable "ami_volume_size" {
  type    = number
  default = 10
}
