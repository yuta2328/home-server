terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.123.1"
    }
  }
}

provider "proxmox" {
  endpoint      = var.endpoint
  random_vm_ids = true

  ssh {
    agent = true
  }
}

variable "endpoint" {
  type = string
}

variable "node" {
  type = string
}

variable "image_datastore" {
  description = "File storage on the target node with Import and Snippets enabled."
  type        = string
  default     = "local"
}

variable "datastore" {
  type    = string
  default = "local-lvm"
}

variable "bridge" {
  type    = string
  default = "vmbr0"
}

resource "proxmox_download_file" "ubuntu" {
  node_name           = var.node
  datastore_id        = var.image_datastore
  content_type        = "import"
  url                 = "https://cloud-images.ubuntu.com/releases/noble/release-20261017/ubuntu-24.04-server-cloudimg-amd64.img"
  file_name           = "ubuntu-24.04-server-cloudimg-amd64-20261017.qcow2"
  checksum_algorithm  = "sha256"
  checksum            = "04e8f2461a16a44e78a370284471f29616cdd9baf1893df25807b71f985b6c94"
  overwrite_unmanaged = false
}

resource "proxmox_virtual_environment_vm" "ubuntu_template" {
  name       = "ubuntu-2404-template"
  node_name  = var.node
  template   = true
  started    = false
  on_boot    = false
  boot_order = ["scsi0"]

  operating_system {
    type = "l26"
  }

  disk {
    datastore_id = var.datastore
    interface    = "scsi0"
    import_from  = proxmox_download_file.ubuntu.id
    size         = 8
  }

  initialization {
    datastore_id = var.datastore
    interface    = "ide2"
  }

  network_device {
    bridge = var.bridge
    model  = "virtio"
  }

  serial_device {}
}
