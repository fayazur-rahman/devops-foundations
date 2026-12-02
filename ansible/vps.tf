# vps.tf — plays the VPS provider's "Create server" button. Nothing else.
# Everything that happens INSIDE the server is Ansible's job.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  backend "s3" {
    bucket       = "fayazur-tfstate"
    key          = "devops-foundations/ansible/vps.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { Project = "ansible-vps-lab", ManagedBy = "terraform" }
  }
}

variable "my_ip_cidr" {
  type        = string
  description = "Who may SSH in: your ISP's CGNAT range (/24) or one address (/32)."
  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0)) && tonumber(split("/", var.my_ip_cidr)[1]) >= 24
    error_message = "my_ip_cidr must be a /24 or narrower, e.g. 103.187.95.0/24."
  }
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_key_pair" "vps" {
  key_name   = "vps-lab"
  public_key = file(pathexpand("~/.ssh/vps-lab.pub"))
}

# The provider's firewall: SSH from you only, web from anyone.
resource "aws_security_group" "vps" {
  name        = "vps-lab"
  description = "VPS lab: SSH from my IP, HTTP from anywhere"

  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "vps" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = "m7i-flex.large" # 2 vCPU, 8 GB, Free plan eligible: both apps + two databases fit
  key_name               = aws_key_pair.vps.key_name
  vpc_security_group_ids = [aws_security_group.vps.id]

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = { Name = "vps-lab" }
}

output "public_ip" {
  value = aws_instance.vps.public_ip
}