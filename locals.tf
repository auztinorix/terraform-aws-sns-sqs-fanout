locals {
  # Naming prefix: {env}-{project} (e.g. dev-shop)
  name_prefix = "${var.env}-${var.project}"

  event_names = {
    # SNS topic base name. The community module appends ".fifo" for FIFO topics.
    topic = "${local.name_prefix}-${var.component}"

    # SQS queue names: {env}-{project}-{key}-{component}
    queues = {
      for key in keys(var.queues) :
      key => "${local.name_prefix}-${key}-${var.component}"
    }
  }

  common_tags = merge(var.tags, {
    Environment = var.env
    Project     = var.project
    ManagedBy   = "terraform"
  })
}
