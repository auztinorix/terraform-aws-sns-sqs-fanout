# 🔐 Consideraciones de seguridad

Este documento describe las decisiones de seguridad del proyecto: cifrado en reposo, control de acceso entre SNS y SQS, y qué reforzar antes de usarlo en producción.

Este repositorio tiene fines **educativos y demostrativos**. Aplica los mecanismos de seguridad por defecto que ofrece AWS sin añadir complejidad operativa innecesaria.

---

## 📣 Reportar una vulnerabilidad

Si encuentras un problema de seguridad, no abras un issue público. Escribe a [fernandez.casasola.steven@gmail.com](mailto:fernandez.casasola.steven@gmail.com) con una descripción del problema y los pasos para reproducirlo.

---

## 🔒 Cifrado en reposo

### 🔹 Amazon SNS

El tópico se cifra con KMS. Por defecto usa la **clave administrada por AWS** `alias/aws/sns`, y puedes indicar otra con la variable `kms_master_key_id`.

- AWS administra y rota la clave.
- No requiere administrar claves ni políticas de clave.

⚠️ **Limitación:** las políticas de las claves administradas por AWS no se pueden modificar. Por eso, servicios como **EventBridge**, **CloudWatch Alarms** o las notificaciones de eventos de **S3** no pueden publicar en un tópico cifrado con `alias/aws/sns`. Para esos casos necesitas una **clave administrada por el cliente (CMK)** cuya política permita al servicio usar la clave.

### 🔹 Amazon SQS

Las colas usan **cifrado administrado por el servicio (SSE-SQS)**, activado por defecto en el módulo `terraform-aws-modules/sqs`.

- SQS administra las claves de cifrado.
- No requiere configuración de KMS.
- SNS puede entregar mensajes a colas con SSE-SQS sin permisos adicionales. Con SSE-KMS, la política de la clave tendría que permitir su uso a `sns.amazonaws.com`.

---

## 🛂 Control de acceso

| Recurso | Política | Efecto |
|---|---|---|
| Tópico SNS | Política por defecto del módulo `terraform-aws-modules/sns`, con la condición `AWS:SourceAccount` igual a la cuenta propietaria | Solo identidades de la propia cuenta pueden publicar, suscribirse o administrar el tópico |
| Cola SQS | Permite `sqs:SendMessage` al servicio `sns.amazonaws.com` con la condición `aws:SourceArn` igual al ARN del tópico | Cada cola acepta mensajes únicamente del tópico creado por el proyecto |

---

## 🔑 Credenciales y estado

- No hay credenciales en el código. Terraform se autentica con un perfil de AWS (`aws_profile`).
- Los archivos `*.tfvars` están en `.gitignore`. Solo se versiona `dev.tfvars.example`.
- El estado de Terraform (`terraform.tfstate`) es **local** y también está en `.gitignore`. No contiene secretos, pero sí ARNs, URLs y políticas de los recursos. Trátalo como información interna.

---

## 🚚 Cifrado en tránsito

Los endpoints de SNS y SQS usan HTTPS. El proyecto **no obliga** a usar TLS en las políticas. Para exigirlo, añade a las políticas del tópico y de las colas una sentencia `Deny` con la condición `aws:SecureTransport = false`.

---

## 🧠 ¿Por qué modelos de cifrado distintos?

SNS y SQS implementan el cifrado de forma diferente. El proyecto usa la opción por defecto de cada servicio para:

- Garantizar que los datos estén cifrados en reposo.
- Reducir la carga operativa.
- Mantener una arquitectura fácil de entender.

---

## ⚠️ Antes de usarlo en producción

Este repositorio **no está listo para producción** sin reforzar la seguridad. Considera:

- **Claves administradas por el cliente (CMK)** para SNS y SQS, con políticas de clave de mínimo privilegio. Son obligatorias si servicios de AWS deben publicar en el tópico.
- **Forzar TLS** con `aws:SecureTransport` en las políticas del tópico y de las colas.
- **IAM de mínimo privilegio** para la identidad que ejecuta Terraform, los publicadores (`sns:Publish` sobre el tópico) y los consumidores (`sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:ChangeMessageVisibility` sobre su cola).
- **Estado remoto cifrado** (por ejemplo S3 con cifrado y bloqueo de estado) en lugar del estado local.
- **Auditoría y monitoreo:** CloudTrail para las llamadas a la API y alarmas de CloudWatch sobre profundidad de cola y antigüedad del mensaje más viejo.
- **Colas de mensajes fallidos (DLQ)** para no perder mensajes que fallan repetidamente.

---

## ✅ Resumen

| Aspecto | Configuración actual | Administración |
|---|---|---|
| Cifrado SNS | SSE con clave KMS administrada por AWS (`alias/aws/sns`) o la que indiques | AWS (o tú, si usas CMK) |
| Cifrado SQS | SSE-SQS | AWS |
| Acceso al tópico | Solo la cuenta propietaria (`AWS:SourceAccount`) | Módulo SNS |
| Acceso a las colas | Solo el tópico del proyecto (`aws:SourceArn`) | Proyecto |
| Cifrado en tránsito | HTTPS en los endpoints, sin forzar por política | AWS |
| Estado de Terraform | Local, excluido de Git | Tú |
