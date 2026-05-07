# === VPC & RESEAU ===
resource "aws_vpc" "meditrack_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name    = "${var.project_name}-vpc"
    Project = var.project_name
  }
}

resource "aws_subnet" "meditrack_public_subnet" {
  vpc_id                  = aws_vpc.meditrack_vpc.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = {
    Name    = "${var.project_name}-public-subnet"
    Project = var.project_name
  }
}

resource "aws_internet_gateway" "meditrack_igw" {
  vpc_id = aws_vpc.meditrack_vpc.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

resource "aws_route_table" "meditrack_public_rt" {
  vpc_id = aws_vpc.meditrack_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.meditrack_igw.id
  }

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

resource "aws_route_table_association" "meditrack_public_rta" {
  subnet_id      = aws_subnet.meditrack_public_subnet.id
  route_table_id = aws_route_table.meditrack_public_rt.id
}

# === BUCKET S3 (SITE STATIQUE) ===
resource "aws_s3_bucket" "meditrack_site" {
  bucket = var.bucket_name
  tags = {
    Name    = "${var.project_name}-site-bucket"
    Project = var.project_name
  }
}

resource "aws_s3_bucket_public_access_block" "meditrack_site_pab" {
  bucket = aws_s3_bucket.meditrack_site.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_website_configuration" "meditrack_site_website" {
  bucket = aws_s3_bucket.meditrack_site.id
  index_document {
    suffix = "index.html"
  }
}

# === CLOUDFRONT (CDN) ===
resource "aws_cloudfront_origin_access_control" "meditrack_oac" {
  name                              = "${var.project_name}-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "meditrack_cdn" {
  origin {
    domain_name              = aws_s3_bucket.meditrack_site.bucket_regional_domain_name
    origin_id                = "S3-${var.bucket_name}"
    origin_access_control_id = aws_cloudfront_origin_access_control.meditrack_oac.id
  }

  enabled             = true
  is_ipv6_enabled     = true
  default_root_object = "index.html"

  default_cache_behavior {
    allowed_methods  = ["GET", "HEAD"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = "S3-${var.bucket_name}"

    forwarded_values {
      query_string = false
      cookies {
        forward = "none"
      }
    }

    viewer_protocol_policy = "redirect-to-https"
    min_ttl                = 0
    default_ttl            = 3600
    max_ttl                = 86400
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

resource "aws_s3_bucket_policy" "meditrack_site_policy" {
  bucket = aws_s3_bucket.meditrack_site.id
  depends_on = [aws_s3_bucket_public_access_block.meditrack_site_pab]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudFrontServicePrincipalReadOnly"
        Effect    = "Allow"
        Principal = {
          Service = "cloudfront.amazonaws.com"
        }
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.meditrack_site.arn}/*"
        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.meditrack_cdn.arn
          }
        }
      }
    ]
  })
}

# === EC2 (SERVEUR WEB) ===
resource "aws_key_pair" "meditrack_keypair" {
  key_name   = var.key_pair_name
  public_key = file("~/.ssh/meditrack-keypair.pub")
}

resource "aws_security_group" "meditrack_ec2_sg" {
  name        = "${var.project_name}-ec2-sg"
  vpc_id      = aws_vpc.meditrack_vpc.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

resource "aws_instance" "meditrack_web" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = var.ec2_instance_type
  key_name               = aws_key_pair.meditrack_keypair.key_name
  subnet_id              = aws_subnet.meditrack_public_subnet.id
  vpc_security_group_ids = [aws_security_group.meditrack_ec2_sg.id]

  root_block_device {
    volume_size = 8
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name    = "${var.project_name}-web-server"
    Project = var.project_name
  }
}
