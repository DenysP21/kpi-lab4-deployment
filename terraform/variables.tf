variable "ssh_public_key" {
  description = "Public SSH key for ansible user"
  type        = string
  default     = "~/.ssh/ansible_kpi_key.pub" 
}