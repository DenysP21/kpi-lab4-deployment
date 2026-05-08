terraform {
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.7.6"
    }
  }
}

provider "libvirt" {
  # Підключення до локального гіпервізора QEMU/KVM
  uri = "qemu:///system"
}

# Завантажуємо офіційний Cloud-образ Ubuntu 24.04
resource "libvirt_volume" "ubuntu_image" {
  name   = "ubuntu-24.04.qcow2"
  pool   = "default"
  source = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.disk-kvm.img"
  format = "qcow2"
}

# Створюємо диски для ВМ на базі образу
resource "libvirt_volume" "worker_disk" {
  name           = "worker.qcow2"
  base_volume_id = libvirt_volume.ubuntu_image.id
  pool           = "default"
  size           = 10737418240 # 10 GB
}

resource "libvirt_volume" "db_disk" {
  name           = "db.qcow2"
  base_volume_id = libvirt_volume.ubuntu_image.id
  pool           = "default"
  size           = 10737418240 # 10 GB
}

# Рендеримо cloud-init
data "template_file" "user_data" {
  template = file("${path.module}/cloud_init.yml")
  vars = {
    ssh_public_key = file(var.ssh_public_key)
  }
}

resource "libvirt_cloudinit_disk" "commoninit" {
  name      = "commoninit.iso"
  user_data = data.template_file.user_data.rendered
  pool      = "default"
}

# Створюємо мережу для ВМ
resource "libvirt_network" "kpi_network" {
  name      = "kpi_network"
  mode      = "nat"
  domain    = "kpi.local"
  addresses = ["192.168.100.0/24"]
}

# ВМ 1: Worker (Web + Nginx)
resource "libvirt_domain" "worker" {
  name   = "worker"
  memory = "1024"
  vcpu   = 1

  cloudinit = libvirt_cloudinit_disk.commoninit.id

  network_interface {
    network_id     = libvirt_network.kpi_network.id
    wait_for_lease = true
  }

  disk {
    volume_id = libvirt_volume.worker_disk.id
  }
  
  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }
}

# ВМ 2: Database
resource "libvirt_domain" "db" {
  name   = "db"
  memory = "1024"
  vcpu   = 1

  cloudinit = libvirt_cloudinit_disk.commoninit.id

  network_interface {
    network_id     = libvirt_network.kpi_network.id
    wait_for_lease = true
  }

  disk {
    volume_id = libvirt_volume.db_disk.id
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }
}

# Виводимо IP адреси після розгортання
output "worker_ip" {
  value = libvirt_domain.worker.network_interface[0].addresses[0]
}

output "db_ip" {
  value = libvirt_domain.db.network_interface[0].addresses[0]
}