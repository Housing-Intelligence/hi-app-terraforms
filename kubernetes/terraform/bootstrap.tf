locals {
  bootstrap_env = templatefile(
    "${path.module}/../scripts/bootstrap.env.tftpl",
    {
      aws_region           = var.aws_region
      cluster_id           = var.cluster_id
      pod_cidr             = var.pod_cidr
      calico_manifest_path = var.calico_manifest_path
      join_parameter_name  = var.join_parameter_name
    }
  )

  control_plane_user_data = templatefile(
    "${path.module}/../scripts/control-plane-cloud-init.tftpl",
    {
      bootstrap_env_b64 = base64encode(local.bootstrap_env)

      prepare_node_b64 = base64encode(
        file("${path.module}/../scripts/prepare-node.sh")
      )

      bootstrap_script_b64 = base64encode(
        file("${path.module}/../scripts/control-plane-bootstrap.sh")
      )

      manifest_loader_script_b64 = base64encode(
        file("${path.module}/../scripts/load-kube-manifest.sh")
      )

      bootstrap_script_path = "/usr/local/sbin/control-plane-bootstrap.sh"

      service_b64 = base64encode(
        file("${path.module}/../scripts/systemd/k8s-control-plane.service")
      )

      manifest_service_b64 = base64encode(
        file("${path.module}/../scripts/systemd/k8s-manifest-loader.service")
      )

      service_path = "/etc/systemd/system/k8s-control-plane.service"
      service_name = "k8s-control-plane.service"

      manifest_service_path = "/etc/systemd/system/k8s-manifest-loader.service"
      manifest_service_name = "k8s-manifest-loader.service"
    }
  )

  worker_user_data = templatefile(
    "${path.module}/../scripts/cloud-init.tftpl",
    {
      bootstrap_env_b64 = base64encode(local.bootstrap_env)

      prepare_node_b64 = base64encode(
        file("${path.module}/../scripts/prepare-node.sh")
      )

      bootstrap_script_b64 = base64encode(
        file("${path.module}/../scripts/worker-bootstrap.sh")
      )

      bootstrap_script_path = "/usr/local/sbin/worker-bootstrap.sh"

      service_b64 = base64encode(
        file("${path.module}/../scripts/systemd/k8s-worker.service")
      )

      service_path = "/etc/systemd/system/k8s-worker.service"
      service_name = "k8s-worker.service"
    }
  )
}
