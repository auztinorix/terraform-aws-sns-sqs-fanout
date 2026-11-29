################################################################
# SQS Queues (terraform-aws-modules/sqs/aws)
################################################################
module "event_queues" {
  source  = "terraform-aws-modules/sqs/aws"
  version = "~> 5.2"

  for_each = var.queues

  name                        = "${local.event_names.queues[each.key]}-sqs"
  fifo_queue                  = each.value.fifo_queue
  content_based_deduplication = each.value.fifo_queue ? each.value.content_based_deduplication : null
  deduplication_scope         = each.value.fifo_queue ? each.value.deduplication_scope : null
  visibility_timeout_seconds  = each.value.visibility_timeout_seconds
  message_retention_seconds   = each.value.message_retention_seconds
  max_message_size            = each.value.max_message_size
  delay_seconds               = each.value.delay_seconds
  receive_wait_time_seconds   = each.value.receive_wait_time_seconds

  # Allow only the fan-out topic to publish into the queue
  create_queue_policy = true
  queue_policy_statements = {
    sns = {
      sid     = "AllowSNSPublish"
      actions = ["sqs:SendMessage"]

      principals = [{
        type        = "Service"
        identifiers = ["sns.amazonaws.com"]
      }]

      condition = [{
        test     = "ArnEquals"
        variable = "aws:SourceArn"
        values   = [module.events_topic.topic_arn]
      }]
    }
  }
}

################################################################
# SNS Topic + SQS subscriptions (terraform-aws-modules/sns/aws)
################################################################
module "events_topic" {
  source  = "terraform-aws-modules/sns/aws"
  version = "~> 7.2"

  name                        = "${local.event_names.topic}-sns"
  fifo_topic                  = var.fifo_topic
  content_based_deduplication = var.fifo_topic ? var.content_based_deduplication : null
  fifo_throughput_scope       = var.fifo_topic ? var.fifo_throughput_scope : null
  kms_master_key_id           = var.kms_master_key_id
  tracing_config              = var.tracing_config

  subscriptions = {
    for key, queue in var.queues : key => {
      protocol             = "sqs"
      endpoint             = module.event_queues[key].queue_arn
      filter_policy        = length(queue.filter_policy) > 0 ? jsonencode(queue.filter_policy) : null
      filter_policy_scope  = length(queue.filter_policy) > 0 ? queue.filter_policy_scope : null
      raw_message_delivery = queue.raw_message_delivery
    }
  }
}
