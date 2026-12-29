output "kms_key_arn" {
  value = aws_kms_key.this.arn
}

output "log_bucket_arn" {
  value = aws_s3_bucket.logs.arn
}

output "log_bucket_id" {
  value = aws_s3_bucket.logs.id
}

output "alarm_topic_arn" {
  value = aws_sns_topic.alarms.arn
}
