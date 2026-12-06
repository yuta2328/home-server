variable "ssh_public_key" {
  type = string
}

variable "vm_ids" {
  type = object({
    web = number
    dev = number
  })

  validation {
    condition     = length(distinct(values(var.vm_ids))) == length(var.vm_ids)
    error_message = "Choose a distinct Proxmox VM ID for each guest."
  }
}

variable "hdd" {
  description = "Existing physical HDD to attach to one guest and mount on first boot."
  type = object({
    guest           = string
    device          = string
    filesystem_uuid = string
    mount_point     = optional(string, "/data")
  })
  default = null
}

resource "proxmox_virtual_environment_file" "hdd_mount" {
  for_each     = var.hdd == null ? {} : { (var.hdd.guest) = var.hdd }
  content_type = "snippets"
  datastore_id = var.image_datastore
  node_name    = var.node

  source_raw {
    file_name = "vm-${var.vm_ids[each.key]}-hdd.yaml"
    data = "#cloud-config\n${yamlencode({
      mounts = [["UUID=${each.value.filesystem_uuid}", each.value.mount_point, "auto", "defaults,nofail", "0", "0"]]
    })}"
  }
}

locals {
  guests = {
    web = { cores = 2, memory = 16384, disk = 32 }
    dev = { cores = 4, memory = 16384, disk = 128 }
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
    type  = "host"
  }

  memory {
    dedicated = each.value.memory
  }

  disk {
    interface    = "scsi0"
    datastore_id = var.datastore
    size         = each.value.disk
  }

  dynamic "disk" {
    for_each = [for hdd in var.hdd[*] : hdd if hdd.guest == each.key]
    content {
      interface         = "scsi1"
      datastore_id      = ""
      path_in_datastore = disk.value.device
      file_format       = "raw"
      backup            = false
      replicate         = false
    }
  }

  network_device {
    bridge = var.bridge
    model  = "virtio"
  }

  initialization {
    vendor_data_file_id = try(proxmox_virtual_environment_file.hdd_mount[each.key].id, null)
    datastore_id        = var.datastore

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

output "mac_addresses" {
  description = "Guest MAC addresses for looking up or reserving DHCP leases."
  value = {
    for name, vm in proxmox_virtual_environment_vm.guest : name => vm.network_device[0].mac_address
  }
}
