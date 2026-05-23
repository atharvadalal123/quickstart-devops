# ---------------------------------------------------------------------------
# Key pair — replace with your actual public key
# ---------------------------------------------------------------------------
resource "aws_key_pair" "deployer" {
  key_name   = "${var.project_name}-key"
  public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDD/2uTGR2CTzM8dDM5BA9wk4SLvlWXh3oOU1e6Hs456hJaOckqjogdmvtJoKlSPPNsLaSMEaEGKRq6Xa3KfhwiOid4gnnuYmfDW3o3EUIhPtH6bI/j2SaqoWtcueR2uuEplixGkMox57HjptcolAs0vHV48S//uLSd1VTs7H+okyLdKRfN+/1Q3m9xZbUtBS7DTDh5BFq0JveBNCRuRAUBKYpWjYtktI3uvcc2XpMWJ0eLP4p9i3c7mlwDSRDvoeediX0jmLnGPQ8rntN2oCjSZHf+Atig5IL/tYAp5oYe1YuDiNGlMiUiNVOcZ6VdJiQmIXLqcZkiI4NLG2bpOAeT atharva dalal@ATHARVAS-HP440"
}

# ---------------------------------------------------------------------------
# Latest Amazon Linux 2023 AMI (free-tier eligible)
# ---------------------------------------------------------------------------
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ---------------------------------------------------------------------------
# Gateway VM (public subnet — has public IP)
# ---------------------------------------------------------------------------
resource "aws_instance" "gateway" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.gateway_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.gateway.id]
  key_name                    = aws_key_pair.deployer.key_name
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.ec2_profile.name

  user_data = templatefile("${path.module}/userdata/gateway.sh.tpl", {
    worker_c_addr   = "${aws_instance.worker_c.private_ip}:50053"
    repo_url        = var.repo_url
  })

  tags = { Name = "${var.project_name}-gateway", Role = "gateway" }

  # Gateway must wait for workers to be provisioned first
  depends_on = [aws_instance.worker_c]
}

# ---------------------------------------------------------------------------
# Worker A (private subnet — Python model host)
# ---------------------------------------------------------------------------
resource "aws_instance" "worker_a" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.worker_instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.workers.id]
  key_name               = aws_key_pair.deployer.key_name
  iam_instance_profile   = aws_iam_instance_profile.ec2_profile.name

  user_data = templatefile("${path.module}/userdata/worker-a.sh.tpl", {
    repo_url = var.repo_url
  })

  tags = { Name = "${var.project_name}-worker-a", Role = "worker-a" }
}

# ---------------------------------------------------------------------------
# Worker B (private subnet — TypeScript middleware)
# ---------------------------------------------------------------------------
resource "aws_instance" "worker_b" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.worker_instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.workers.id]
  key_name               = aws_key_pair.deployer.key_name
  iam_instance_profile     = aws_iam_instance_profile.ec2_profile.name
  user_data = templatefile("${path.module}/userdata/worker-b.sh.tpl", {
    worker_a_addr = "${aws_instance.worker_a.private_ip}:50051"
    repo_url      = var.repo_url
  })

  tags = { Name = "${var.project_name}-worker-b", Role = "worker-b" }
  depends_on = [aws_instance.worker_a]
}

# ---------------------------------------------------------------------------
# Worker C (private subnet — TypeScript orchestrator)
# ---------------------------------------------------------------------------
resource "aws_instance" "worker_c" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.worker_instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.workers.id]
  key_name               = aws_key_pair.deployer.key_name
  iam_instance_profile   = aws_iam_instance_profile.ec2_profile.name
  user_data = templatefile("${path.module}/userdata/worker-c.sh.tpl", {
    worker_b_addr = "${aws_instance.worker_b.private_ip}:50052"
    repo_url      = var.repo_url
  })

  tags = { Name = "${var.project_name}-worker-c", Role = "worker-c" }
  depends_on = [aws_instance.worker_b]
}
# IAM role so EC2 Instance Connect works
resource "aws_iam_instance_profile" "ec2_profile" {
  name = "${var.project_name}-ec2-profile"
  role = aws_iam_role.ec2_role.name
}

resource "aws_iam_role" "ec2_role" {
  name = "${var.project_name}-ec2-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ec2_connect" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/EC2InstanceConnect"
}
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
