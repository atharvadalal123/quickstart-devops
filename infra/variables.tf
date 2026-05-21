variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for all resource names"
  type        = string
  default     = "quickstart"
}

variable "gateway_instance_type" {
  description = "EC2 instance type for the API gateway"
  type        = string
  default     = "t2.micro"  # free-tier eligible
}

variable "worker_instance_type" {
  description = "EC2 instance type for each worker VM"
  type        = string
  default     = "t2.micro"  # free-tier eligible; upgrade if model needs more RAM
}

variable "ssh_public_key" {
  description = "SSH public key to install on all VMs (contents of your ~/.ssh/id_rsa.pub)"
  type        = string
}

variable "operator_cidr" {
  description = "Your IP address in CIDR notation for SSH access to the gateway (e.g. '203.0.113.5/32')"
  type        = string
}

variable "repo_url" {
  description = "Git URL of this repo (used by startup scripts to clone and deploy)"
  type        = string
  default     = "https://github.com/YOUR_USERNAME/quickstart-devops.git"
}
