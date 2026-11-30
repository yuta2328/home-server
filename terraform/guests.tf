variable "ssh_public_key" {
  type = string
}

variable "vm_ids" {
  type = object({
    web       = number
    dev       = number
    tailscale = number
    db        = number
  })

  validation {
    condition     = length(distinct(values(var.vm_ids))) == length(var.vm_ids)
    error_message = "Choose a distinct Proxmox VM ID for each guest."
  }
}

locals {
  guests = {
    web       = { cores = 2, memory = 4096, disk = 32 }
    dev       = { cores = 4, memory = 4096, disk = 64 }
    tailscale = { cores = 1, memory = 1024, disk = 16 }
    db        = { cores = 2, memory = 4096, disk = 64 }
  }
}

resource "proxmox_virtual_environment_vm" "guest" {
  for_each = local.guests

  name      = each.key
  node_name = var.node
  vm_id     = var.vm_ids[each.key]
  started   = true
  on_boot   = true

  clone {
    vm_id        = proxmox_virtual_environment_vm.ubuntu_template.vm_id
    full         = true
    datastore_id = var.datastore
  }

  agent {
    enabled = false
  }

  cpu {
    cores = each.value.cores
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    interface    = "scsi0"
    datastore_id = var.datastore
    size         = each.value.disk
  }

  network_device {
    bridge = var.bridge
    model  = "virtio"
  }

  initialization {
    datastore_id        = var.datastore
    vendor_data_file_id = each.key == "db" ? proxmox_virtual_environment_file.mysql.id : null

    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }

    user_account {
      username = "yuta"
      keys     = [trimspace(var.ssh_public_key)]
    }
  }
}

resource "proxmox_virtual_environment_file" "mysql" {
  node_name    = var.node
  datastore_id = var.image_datastore
  content_type = "snippets"

  source_raw {
    file_name = "home-server-db-${var.vm_ids.db}-mysql.yaml"
    data      = <<-CLOUD_CONFIG
      #cloud-config
      package_update: true
      packages:
        - mysql-server
      runcmd:
        - [systemctl, enable, --now, mysql.service]
    CLOUD_CONFIG
  }
}

output "mac_addresses" {
  description = "Guest MAC addresses for looking up or reserving DHCP leases."
  value = {
    for name, vm in proxmox_virtual_environment_vm.guest : name => vm.network_device[0].mac_address
  }
}
