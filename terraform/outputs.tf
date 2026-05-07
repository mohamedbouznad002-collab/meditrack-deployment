output "cloudfront_url" {
  value = "https://${aws_cloudfront_distribution.meditrack_cdn.domain_name}"
}

output "ec2_public_ip" {
  value = aws_instance.meditrack_web.public_ip
}

output "s3_bucket_name" {
  value = aws_s3_bucket.meditrack_site.id
}
