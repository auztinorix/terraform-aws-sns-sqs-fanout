# Terraform AWS SNS-SQS Fanout

[![Terraform](https://img.shields.io/badge/Terraform-~%3E%201.14-623CE4?logo=terraform)](https://www.terraform.io/)
[![AWS Provider](https://img.shields.io/badge/AWS_Provider-%3E%3D%206.67-FF9900?logo=amazon-aws)](https://registry.terraform.io/providers/hashicorp/aws/latest)
[![SNS module](https://img.shields.io/badge/terraform--aws--modules%2Fsns-~%3E%207.2-844FBA)](https://registry.terraform.io/modules/terraform-aws-modules/sns/aws/latest)
[![SQS module](https://img.shields.io/badge/terraform--aws--modules%2Fsqs-~%3E%205.2-844FBA)](https://registry.terraform.io/modules/terraform-aws-modules/sqs/aws/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Proyecto de Terraform que despliega el patrón **pub/sub con fanout** en AWS: un tópico **Amazon SNS** que distribuye mensajes a varias colas **Amazon SQS**, cada una con su propia política de filtrado. Soporta tópicos y colas **FIFO** y **Standard**.

Está construido sobre los módulos de la comunidad [terraform-aws-modules/sns/aws](https://registry.terraform.io/modules/terraform-aws-modules/sns/aws/latest) y [terraform-aws-modules/sqs/aws](https://registry.terraform.io/modules/terraform-aws-modules/sqs/aws/latest), en lugar de módulos locales.

---

## 🗂️ Qué crea

```mermaid
graph LR
    P[Publicador] --> T[SNS Topic]
    T -->|"destination = API"| Q1[SQS api]
    T -->|"destination = EMAIL<br/>priority = HIGH / MEDIUM"| Q2[SQS email]
    T -->|"sin filtro"| Q3[SQS audit]
    Q1 --> C1[Consumidor]
    Q2 --> C2[Consumidor]
    Q3 --> C3[Consumidor]

    style T fill:#FF9900
    style Q1 fill:#527FFF
    style Q2 fill:#527FFF
    style Q3 fill:#527FFF
```

| Recurso | Cantidad | Módulo | Detalle |
|---|---|---|---|
| `aws_sns_topic` | 1 | `module.events_topic` | Cifrado con KMS, X-Ray opcional, FIFO opcional |
| `aws_sns_topic_policy` | 1 | `module.events_topic` | Política por defecto del módulo: solo la cuenta propietaria puede operar el tópico |
| `aws_sns_topic_subscription` | 1 por cola | `module.events_topic` | Protocolo `sqs`, con `filter_policy` y `raw_message_delivery` |
| `aws_sqs_queue` | 1 por entrada de `queues` | `module.event_queues[key]` | FIFO o Standard, cifrado SSE-SQS |
| `aws_sqs_queue_policy` | 1 por cola | `module.event_queues[key]` | Permite `sqs:SendMessage` solo al tópico creado (condición `aws:SourceArn`) |

### Estructura

```
.
├── main.tf          # Llamadas a los módulos SNS y SQS
├── locals.tf        # Convención de nombres y tags comunes
├── variables.tf     # Variables de entrada con validaciones
├── outputs.tf       # Salida event_messaging_resources
├── providers.tf     # Provider AWS (perfil y default_tags)
├── versions.tf      # Versiones de Terraform y provider
├── environment-vars/
│   └── dev.tfvars.example  # Ejemplo de variables (copiar a dev.tfvars)
├── .gitignore       # Excluye state, .terraform/ y *.tfvars
├── LICENSE          # Licencia MIT
├── README.md        # Esta documentación
└── SECURITY.md      # Decisiones de seguridad y reporte de vulnerabilidades
```

### Convención de nombres

| Recurso | Patrón | Ejemplo |
|---|---|---|
| Tópico Standard | `{env}-{project}-{component}-sns` | `dev-demo-notifications-sns` |
| Tópico FIFO | igual, con sufijo `.fifo` | `dev-demo-notifications-sns.fifo` |
| Cola Standard | `{env}-{project}-{key}-{component}-sqs` | `dev-demo-email-notifications-sqs` |
| Cola FIFO | igual, con sufijo `.fifo` | `dev-demo-email-notifications-sqs.fifo` |

Los módulos añaden el sufijo `.fifo` automáticamente. Todos los recursos reciben los tags `Environment`, `Project` y `ManagedBy = terraform` mediante `default_tags` del provider, más los que indiques en `tags`.

---

## 📋 Requisitos

| Herramienta | Versión |
|---|---|
| [Terraform](https://developer.hashicorp.com/terraform/install) | `~> 1.14` |
| Provider `hashicorp/aws` | `>= 6.67` (mínimo exigido por el módulo SNS v7) |
| [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | 2.x (para autenticarte y probar) |

Necesitas un perfil de AWS configurado en `~/.aws/credentials` o `~/.aws/config`, con una región definida. El proyecto lo usa mediante la variable `aws_profile`.

Permisos mínimos de la identidad que ejecuta Terraform: crear, modificar, leer y borrar tópicos SNS, políticas de tópico, suscripciones, colas SQS y políticas de cola (`sns:CreateTopic`, `sns:SetTopicAttributes`, `sns:Subscribe`, `sns:TagResource`, `sqs:CreateQueue`, `sqs:SetQueueAttributes`, `sqs:TagQueue`, y sus equivalentes de lectura y borrado).

---

## ⚡ Inicio rápido

```bash
# 1. Clonar el repositorio
git clone https://github.com/auztinorix/terraform-aws-sns-sqs-fanout.git
cd terraform-aws-sns-sqs-fanout

# 2. Configurar variables
cp environment-vars/dev.tfvars.example environment-vars/dev.tfvars
# Edita dev.tfvars: aws_profile, project, component y queues

# 3. Inicializar Terraform
terraform init

# 4. Planificar cambios
terraform plan  -var-file="environment-vars/dev.tfvars"

# 5. Desplegar infraestructura
terraform apply -var-file="environment-vars/dev.tfvars"
```

Los archivos `*.tfvars` están en `.gitignore`. Solo se versiona el `.example`.

---

## 🔧 Ejemplos de configuración

Los dos ejemplos usan el mismo caso que [`environment-vars/dev.tfvars.example`](environment-vars/dev.tfvars.example): proyecto `demo`, componente `notifications` y las colas `api`, `email` y `audit`.

### FIFO con filtrado por atributos

Versión resumida de `dev.tfvars.example`:

```hcl
aws_profile = "default"
env         = "dev"
project     = "demo"   # exactamente 4 caracteres
component   = "notifications"

fifo_topic                  = true
content_based_deduplication = true

queues = {
  api = {
    fifo_queue                  = true
    content_based_deduplication = true
    filter_policy_scope         = "MessageAttributes"
    filter_policy = {
      destination = ["API"]
    }
  }

  email = {
    fifo_queue                  = true
    content_based_deduplication = true
    visibility_timeout_seconds  = 60
    filter_policy_scope         = "MessageAttributes"
    filter_policy = {
      destination = ["EMAIL"]
      priority    = ["HIGH", "MEDIUM"]
    }
  }

  # Sin filtro: recibe todos los mensajes
  audit = {
    fifo_queue                  = true
    content_based_deduplication = true
    visibility_timeout_seconds  = 300
    message_retention_seconds   = 1209600 # 14 días
    raw_message_delivery        = true
  }
}
```

### Standard

Las mismas colas sin los atributos FIFO. Para pasar de FIFO a Standard solo cambian `fifo_topic`, `fifo_queue` y `content_based_deduplication`:

```hcl
aws_profile = "default"
env         = "dev"
project     = "demo"
component   = "notifications"

fifo_topic = false

queues = {
  api = {
    filter_policy_scope = "MessageAttributes"
    filter_policy       = { destination = ["API"] }
  }

  email = {
    visibility_timeout_seconds = 60
    filter_policy_scope        = "MessageAttributes"
    filter_policy = {
      destination = ["EMAIL"]
      priority    = ["HIGH", "MEDIUM"]
    }
  }

  audit = {
    visibility_timeout_seconds = 300
    message_retention_seconds  = 1209600
    raw_message_delivery       = true
  }
}
```

---

## 📥 Variables de entrada

### Contexto global

| Variable | Tipo | Por defecto | Descripción |
|---|---|---|---|
| `aws_profile` | `string` | requerida | Perfil de AWS CLI |
| `env` | `string` | requerida | `dev`, `qas`, `stg` o `prd` |
| `project` | `string` | requerida | 4 caracteres, empieza con letra, minúsculas y números |
| `component` | `string` | requerida | Componente o dominio (p. ej. `notifications`). 2 a 50 caracteres, minúsculas, números y guiones; empieza con letra y no termina en guion |
| `tags` | `map(string)` | `{}` | Tags adicionales |

### Tópico SNS

| Variable | Tipo | Por defecto | Descripción |
|---|---|---|---|
| `fifo_topic` | `bool` | `false` | Crea un tópico FIFO |
| `kms_master_key_id` | `string` | `alias/aws/sns` | Clave KMS del tópico |
| `fifo_throughput_scope` | `string` | `MessageGroup` | `MessageGroup` o `Topic` (solo FIFO) |
| `tracing_config` | `string` | `PassThrough` | `PassThrough` o `Active` (X-Ray) |
| `content_based_deduplication` | `bool` | `false` | Deduplicación por contenido (solo FIFO) |

### Colas SQS (`queues`)

Mapa de objetos. La clave forma parte del nombre de la cola y de la suscripción (1 a 50 caracteres, minúsculas, números y guiones). Se requiere al menos una cola.

| Atributo | Por defecto | Rango o valores |
|---|---|---|
| `visibility_timeout_seconds` | `30` | 0 a 43200 |
| `message_retention_seconds` | `345600` (4 días) | 60 a 1209600 |
| `max_message_size` | `262144` | 1024 a 262144 |
| `delay_seconds` | `0` | 0 a 900 |
| `receive_wait_time_seconds` | `0` | 0 a 20 (20 = long polling) |
| `fifo_queue` | `false` | |
| `content_based_deduplication` | `false` | Solo FIFO |
| `deduplication_scope` | `queue` | `queue` o `messageGroup` (solo FIFO) |
| `filter_policy_scope` | `MessageBody` | `MessageAttributes` o `MessageBody`. Se ignora si no hay filtro |
| `filter_policy` | `{}` | Mapa de atributo a lista de valores. `{}` = sin filtro, la cola recibe todo |
| `raw_message_delivery` | `false` | Entrega el mensaje sin el sobre de SNS |

## 📤 Salidas

`event_messaging_resources`:

```hcl
{
  topic   = { name, arn }
  queues  = { <key> = { name, arn, url } }
  context = { environment, project }
}
```

```bash
terraform output -json event_messaging_resources
```

---

## 🎓 Probar el flujo

Publicar en el tópico FIFO de `dev.tfvars.example`:

```bash
aws sns publish \
  --topic-arn "arn:aws:sns:<region>:<account-id>:dev-demo-notifications-sns.fifo" \
  --message '{"notificationId":"NTF-001","to":"user@example.com"}' \
  --message-attributes '{"destination":{"DataType":"String","StringValue":"EMAIL"},"priority":{"DataType":"String","StringValue":"HIGH"}}' \
  --message-group-id "notifications" \
  --message-deduplication-id "NTF-001"
```

Resultado esperado:

| Cola | ¿Recibe el mensaje? | Motivo |
|---|---|---|
| `api` | No | `destination` no es `API` |
| `email` | Sí | `destination = EMAIL` y `priority = HIGH` |
| `audit` | Sí | No tiene filtro |

Leer de una cola:

```bash
aws sqs receive-message --queue-url "<url de la salida>" --wait-time-seconds 20
```

---

## ⚠️ Reglas importantes

- Una cola **FIFO** solo puede suscribirse a un tópico **FIFO**. El proyecto no valida esta combinación y el error aparece al aplicar. Un tópico FIFO sí puede entregar a colas Standard, pero esas colas pierden el orden y pueden recibir duplicados.
- `filter_policy_scope` es `MessageBody` por defecto. Si filtras por atributos del mensaje, defínelo como `MessageAttributes`.
- Con `raw_message_delivery = true` el consumidor recibe el cuerpo original, sin el JSON de SNS.
- En FIFO, cada publicación requiere `MessageGroupId`, y `MessageDeduplicationId` si no usas deduplicación por contenido.

---

## 🔒 Seguridad

- SNS se cifra en reposo con `alias/aws/sns` (clave administrada por AWS) o la clave que indiques. Con la clave administrada por AWS, servicios como EventBridge o CloudWatch no pueden publicar en el tópico. Para eso usa una CMK propia.
- SQS usa el cifrado administrado por el servicio (SSE-SQS).
- La política del tópico solo permite operar a la cuenta propietaria.
- Cada cola acepta mensajes únicamente del tópico creado por el proyecto.
- No hay credenciales en el código. La autenticación usa perfiles de AWS.

Más detalle, recomendaciones para producción y cómo reportar vulnerabilidades en [SECURITY.md](SECURITY.md).

---

## 🚧 Limitaciones

- No crea colas de mensajes fallidos (DLQ). El módulo SQS lo soporta (`create_dlq`, `redrive_policy`), pero el proyecto no lo expone todavía.
- No crea alarmas de CloudWatch.
- No usa claves KMS administradas por el cliente para SQS.
- El estado de Terraform es local. Configura un backend remoto para trabajo en equipo.
- La raíz declara el provider y requiere `aws_profile`, así que no está pensada para usarse como módulo desde otro proyecto.

---

## 🧹 Limpieza

```bash
# Ver qué se va a destruir
terraform plan -destroy -var-file="environment-vars/dev.tfvars"

# Destruir (pide confirmación)
terraform destroy -var-file="environment-vars/dev.tfvars"
```

💡 SNS y SQS cobran por uso (peticiones y entregas), no por tener el tópico o las colas creados. Aun así, destruye los entornos de prueba al terminar para no dejar recursos huérfanos ni mensajes retenidos en las colas.

---

## 🆘 Problemas frecuentes

| Síntoma | Qué revisar |
|---|---|
| Los mensajes no llegan a una cola | El `filter_policy` y el `filter_policy_scope` coinciden con cómo publicas. Si la cola es FIFO, el tópico también debe serlo. |
| Error de validación al planificar | `project` debe tener 4 caracteres y `env` ser `dev`, `qas`, `stg` o `prd`. |
| Error de versión del provider en `init` | El módulo SNS v7 exige `hashicorp/aws >= 6.67`. Ejecuta `terraform init -upgrade`. |
| `rate exceeded` | `terraform apply -parallelism=1` |

---

## 🌟 Contribuir y agradecimientos

Si este proyecto te ayudó, considera:

- ⭐ Darle una estrella en GitHub
- 🐦 Compartirlo en redes sociales
- 📝 Escribir sobre tu experiencia
- 🤝 Contribuir con mejoras mediante issues o pull requests en [GitHub](https://github.com/auztinorix/terraform-aws-sns-sqs-fanout)

Soporte y contacto: [fernandez.casasola.steven@gmail.com](mailto:fernandez.casasola.steven@gmail.com)

Este proyecto se apoya en los módulos [terraform-aws-modules/sns](https://github.com/terraform-aws-modules/terraform-aws-sns) y [terraform-aws-modules/sqs](https://github.com/terraform-aws-modules/terraform-aws-sqs), mantenidos por [Anton Babenko](https://github.com/antonbabenko) y sus colaboradores. Gracias por su trabajo.

**Creado con ❤️ para la comunidad AWS por [Auztinorix](https://github.com/auztinorix)**

---

## 📄 Licencia

MIT. Ver [LICENSE](LICENSE).

---

<div align="center">

[![GitHub Stars](https://img.shields.io/github/stars/auztinorix/terraform-aws-sns-sqs-fanout?style=social)](https://github.com/auztinorix/terraform-aws-sns-sqs-fanout)
[![GitHub Forks](https://img.shields.io/github/forks/auztinorix/terraform-aws-sns-sqs-fanout?style=social)](https://github.com/auztinorix/terraform-aws-sns-sqs-fanout/fork)

[⬆️ Volver arriba](#terraform-aws-sns-sqs-fanout)

</div>
