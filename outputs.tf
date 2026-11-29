output "event_messaging_resources" {
  description = "Event-driven messaging infrastructure (SNS topic and SQS queues)"

  value = {
    topic = {
      name = module.events_topic.topic_name
      arn  = module.events_topic.topic_arn
    }

    queues = {
      for key, value in module.event_queues : key => {
        name = value.queue_name
        arn  = value.queue_arn
        url  = value.queue_url
      }
    }

    context = {
      environment = var.env
      project     = var.project
    }
  }
}
