
packer {
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = "~> 1.0"
    }
  }
}

# ============================================================
# Source AMI
# ============================================================

source "amazon-ebs" "kubernetes" {
  region = var.aws_region

  ami_name = "${var.ami_name}-${formatdate("YYYYMMDD-hhmmss", timestamp())}"

  instance_type = var.instance_type

  source_ami_filter {
    filters = {
      name                = "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"
      root-device-type    = "ebs"
      virtualization-type = "hvm"
    }

    owners      = ["099720109477"]
    most_recent = true
  }

  subnet_id = var.subnet_id

  associate_public_ip_address               = true
  temporary_security_group_source_public_ip = true
  communicator                              = "ssh"
  ssh_interface                             = "public_ip"

  ssh_username                              = "ubuntu"
  ssh_port                                  = 22
  ssh_timeout                               = "20m"

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  launch_block_device_mappings {
    device_name           = "/dev/sda1"
    volume_size           = var.ami_volume_size
    volume_type           = "gp3"
    delete_on_termination = true
  }

  tags = {
    Name      = var.ami_name
    OS        = "Ubuntu-24.04"
    ManagedBy = "Packer"
    Purpose   = "Kubernetes-Lab"
  }

  run_tags = {
    Name      = "kubernetes-packer-builder"
    ManagedBy = "Packer"
  }
}


# ============================================================
# Build
# ============================================================

build {
  name = "kubernetes"

  sources = [
    "source.amazon-ebs.kubernetes"
  ]


  # ----------------------------------------------------------
  # 1. System dependencies and configuration
  # ----------------------------------------------------------

  provisioner "shell" {
    inline = [

      "sudo apt-get update",

      "sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y",

      "sudo apt-get install -y ca-certificates curl unzip gnupg apt-transport-https conntrack socat ipset ebtables ethtool openssh-server",

      # Disable swap
      "sudo swapoff -a",

      "sudo sed -i '/[[:space:]]swap[[:space:]]/ s/^/#/' /etc/fstab",

      # Kernel modules
      "echo 'overlay' | sudo tee /etc/modules-load.d/k8s.conf",
      "echo 'br_netfilter' | sudo tee -a /etc/modules-load.d/k8s.conf",

      "sudo modprobe overlay",
      "sudo modprobe br_netfilter",

      # Kubernetes sysctl
      "echo 'net.bridge.bridge-nf-call-iptables = 1' | sudo tee /etc/sysctl.d/k8s.conf",
      "echo 'net.bridge.bridge-nf-call-ip6tables = 1' | sudo tee -a /etc/sysctl.d/k8s.conf",
      "echo 'net.ipv4.ip_forward = 1' | sudo tee -a /etc/sysctl.d/k8s.conf",

      "sudo sysctl --system",

      "echo 'System configuration completed'"
    ]
  }

  # ----------------------------------------------------------
  # 2. Install AWS CLI v2
  # ----------------------------------------------------------

  provisioner "shell" {
    script = "${path.root}/scripts/00-install-aws-cli.sh"
  }


  # ----------------------------------------------------------
  # 3. Install containerd
  # ----------------------------------------------------------

  provisioner "shell" {
    inline = [

      "sudo apt-get update",

      "sudo apt-get install -y containerd",

      # Generate default configuration
      "sudo mkdir -p /etc/containerd",

      "sudo containerd config default | sudo tee /etc/containerd/config.toml",

      # Enable systemd cgroup driver
      "sudo sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml",

      # Enable containerd
      "sudo systemctl enable containerd",

      "sudo systemctl restart containerd",

      # Verify
      "containerd --version",

      "sudo systemctl is-active containerd"
    ]
  }


  # ----------------------------------------------------------
  # 4. Install Kubernetes
  # ----------------------------------------------------------

  provisioner "shell" {

    environment_vars = [
      "KUBERNETES_MINOR_VERSION=${var.kubernetes_minor_version}"
    ]

    inline = [

      "sudo apt-get update",

      "sudo apt-get install -y ca-certificates curl",

      # Kubernetes official repository
      "sudo mkdir -p /etc/apt/keyrings",

      "curl -fsSL https://pkgs.k8s.io/core:/stable:/v${var.kubernetes_minor_version}/deb/Release.key | sudo tee /etc/apt/keyrings/kubernetes-apt-keyring.asc > /dev/null",

      "sudo chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.asc",

      "echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.asc] https://pkgs.k8s.io/core:/stable:/v${var.kubernetes_minor_version}/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list",

      "sudo apt-get update",

      # Install Kubernetes components
      "sudo apt-get install -y kubelet kubeadm kubectl",

      # Prevent automatic upgrades
      "sudo apt-mark hold kubelet kubeadm kubectl",

      # Enable kubelet
      "sudo systemctl enable kubelet",

      # Verify Kubernetes packages
      "kubeadm version",

      "kubelet --version",

      "kubectl version --client",

      # Pull Kubernetes images
      "sudo systemctl restart containerd",

      "sudo kubeadm config images pull --kubernetes-version v$(kubeadm version -o short | sed 's/^v//')",

      "echo 'Kubernetes installation completed'"
    ]
  }


  # ----------------------------------------------------------
  # 5. Prepare directories
  # ----------------------------------------------------------

  provisioner "shell" {
    inline = [

      "sudo mkdir -p /opt/kubernetes",

      "sudo mkdir -p /etc/kubernetes",

      "sudo mkdir -p /opt/kubernetes/scripts",

      "sudo mkdir -p /var/log/kubernetes",

      "sudo chown -R root:root /opt/kubernetes",

      "echo 'Kubernetes directories prepared'"
    ]
  }

  # ----------------------------------------------------------
  # 6. Install the ECR kubelet credential provider
  # ----------------------------------------------------------

  provisioner "shell" {
    environment_vars = [
      "AWS_REGION=${var.aws_region}",
      "ECR_CREDENTIAL_PROVIDER_VERSION=v${var.kubernetes_minor_version}.0"
    ]

    script = "${path.root}/scripts/06-install-ecr-credential-provider.sh"
  }

  # ----------------------------------------------------------
  # 7. Bake Calico manifest and images for private-subnet boots
  # ----------------------------------------------------------

  provisioner "shell" {
    environment_vars = [
      "CALICO_VERSION=${var.calico_version}"
    ]

    script = "${path.root}/scripts/05-prepare-calico.sh"
  }

  # ----------------------------------------------------------
  # 8. Install SSM Agent
  # ----------------------------------------------------------


  provisioner "shell" {
  inline = [
    "echo 'Installing SSM Agent...'",

    # Install snapd if it is not available
    "sudo apt-get update",
    "sudo apt-get install -y snapd",

    # Install or refresh SSM Agent
    "if sudo snap list amazon-ssm-agent >/dev/null 2>&1; then sudo snap refresh amazon-ssm-agent; else sudo snap install amazon-ssm-agent --classic; fi",

    # Enable SSM Agent for future EC2 boots
    "sudo systemctl enable snap.amazon-ssm-agent.amazon-ssm-agent.service",

    # Verify installation
    "sudo snap list amazon-ssm-agent",
    "sudo systemctl is-enabled snap.amazon-ssm-agent.amazon-ssm-agent.service",

    "echo 'SSM Agent installation completed.'"
  ]
}


  # ----------------------------------------------------------
  # 9. Cleanup
  # ----------------------------------------------------------

    provisioner "shell" {
    inline = [
        "sudo systemctl stop kubelet || true",

        "sudo apt-get clean",
        "sudo rm -rf /var/lib/apt/lists/*",

        "sudo cloud-init clean --logs --seed || true",

        "sudo truncate -s 0 /etc/machine-id",

        "sudo rm -f /root/.bash_history",
        "sudo rm -f /home/ubuntu/.bash_history"
        ]
    }
}
