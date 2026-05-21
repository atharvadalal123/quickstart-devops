# ---------------------------------------------------------------------------
# Gateway security group
# Inbound: HTTP (80) from internet, SSH (22) from your IP only
# Outbound: all (needs to reach workers on gRPC port)
# ---------------------------------------------------------------------------
resource "aws_security_group" "gateway" {
  name        = "${var.project_name}-gateway-sg"
  description = "API gateway — public HTTP + restricted SSH"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from internet (for future TLS)"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "SSH from operator IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.operator_cidr]
  }

  egress {
    description = "All outbound (to reach workers)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-gateway-sg" }
}

# ---------------------------------------------------------------------------
# Workers security group
# Inbound: gRPC ports from PRIVATE subnet only (10.0.0.0/16)
#          SSH from gateway's internal IP (via bastion pattern)
# Outbound: private subnet only (workers only talk to each other)
# ---------------------------------------------------------------------------
resource "aws_security_group" "workers" {
  name        = "${var.project_name}-workers-sg"
  description = "Worker VMs — gRPC from private subnet only, no public internet"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "gRPC Worker A port — from VPC internal only"
    from_port   = 50051
    to_port     = 50051
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  ingress {
    description = "gRPC Worker B port — from VPC internal only"
    from_port   = 50052
    to_port     = 50052
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  ingress {
    description = "gRPC Worker C port — from VPC internal only"
    from_port   = 50053
    to_port     = 50053
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  ingress {
    description = "SSH from gateway (bastion) only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.1.0/24"]
  }

  egress {
    description = "Outbound within VPC only"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["10.0.0.0/16"]
  }

  tags = { Name = "${var.project_name}-workers-sg" }
}
