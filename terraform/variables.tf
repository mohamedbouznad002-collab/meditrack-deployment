variable "aws_region" {
  default     = "eu-west-3"
}

variable "project_name" {
  default     = "meditrack"
}

variable "bucket_name" {
  # ATTENTION : Change ce nom s'il existe déjà sur AWS !
  default     = "meditrack-static-site-votre-nom-2026"
}

variable "ec2_instance_type" {
  default     = "t3.micro"
}

variable "key_pair_name" {
  default     = "meditrack-keypair"
}
