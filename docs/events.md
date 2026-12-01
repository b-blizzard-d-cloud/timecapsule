# События TimeCapsule (ЛР7)

Фоновые задачи вынесены из веб-запросов. Веб-сервер публикует событие в тему SNS
`timecapsule-dev-events` и сразу отвечает пользователю. Очередь `timecapsule-dev-mail` получает
сообщения темы и передаёт их Lambda-функции `timecapsule-dev-mailer`, которая пишет строки в таблицу
`notifications`. Функция `timecapsule-dev-opener` открывает капсулы по расписанию EventBridge Scheduler.

Все значения времени в событиях даны в UTC, формат ISO 8601 (`2026-12-01T09:30:00Z`).

## 1. `capsule.sealed`: публикует веб-сервер

Публикуется в функции `events_publish_capsule_sealed()` (`src/events.php`) после записи капсулы в базу.

```json
{
  "type": "capsule.sealed",
  "version": 1,
  "eventId": "6b1f0c5e-2d3a-4f8e-9a64-1c7d2e8b5a10",
  "occurredAt": "2026-12-01T08:15:04Z",
  "capsule": { "id": 12, "openAt": "2026-12-01T09:30:00Z" },
  "recipient": { "userId": 3 }
}
```

- `eventId` - UUID версии 4. Mailer по нему отличает повторную доставку от нового события (ADR-0006).
- В событии `capsule.sealed` нет заголовка капсулы, текста сообщения, адреса получателя и вложения.
  Эти данные mailer читает из базы по `capsule.id`, поэтому при изменении заголовка событие не устаревает.
  Это не относится к записи о вызове opener (раздел 2): в ней есть заголовок и адрес получателя.
- Атрибутов сообщения нет: подписка очереди не фильтрует.

## 2. Запись о вызове `timecapsule-dev-opener`: публикует служба Lambda

Opener запускается асинхронно раз в минуту (`cron(* * * * ? *)`, часовой пояс `Europe/Chisinau`).
Назначение `OnSuccess` для успешных вызовов - тема `timecapsule-dev-events`. Служба Lambda публикует
запись о вызове, а не код функции. Код возвращает результат:

```json
{ "type": "capsules.opened", "count": 1,
  "opened": [ { "id": 12, "userId": 3, "title": "Letter to 2027", "recipient": "user@example.test", "openAt": "2026-12-01T09:30:00.000Z" } ] }
```

Запись о вызове, которую получает очередь, содержит поля `requestContext` (в нём `requestId`) и
`responsePayload` (это результат выше). Запись приходит после каждого успешного вызова, даже когда
`count` равен 0. Mailer узнаёт такую запись по полю `responsePayload`, а ключ идемпотентности для неё -
`requestContext.requestId`.

## 3. Подписки на тему

| Подписчик | Протокол | Фильтр | Что получает |
| --- | --- | --- | --- |
| очередь `timecapsule-dev-mail` | SQS | нет (`RawMessageDelivery` выключено) | все события: `capsule.sealed` и записи о вызове opener |
| моя почта | email | `FilterPolicyScope` = `MessageBody`, `responsePayload.count` > 0 | только письма об открытых капсулах |

Конверт SNS в очереди: тело сообщения - JSON SNS, полезная нагрузка - в поле `Message`. Mailer
разворачивает его сам.

## 4. Что пишет mailer в `notifications`

| Событие | Строка | Ключ идемпотентности (`processed_events.event_id`) |
| --- | --- | --- |
| `capsule.sealed` | `Capsule "<title>" was sealed for you until <дата> UTC.` | `eventId` |
| запись о вызове с `count` > 0 | по одной строке на капсулу: `Your capsule "<title>" is now open.` | `requestContext.requestId` |

Строки и отметка в `processed_events` пишутся в одной транзакции. Повторная доставка того же ключа
ничего не пишет.

## 5. Ошибки

- Mailer не смог обработать сообщение: сообщение возвращается в очередь (`ReportBatchItemFailures`).
  После пяти неудачных получений оно попадает в `timecapsule-dev-mail-dlq`.
- Opener вернул ошибку: повторов нет (`MaximumRetryAttempts` = 0), следующий запуск через минуту
  откроет оставшиеся капсулы, потому что `UPDATE` выбирает только `opened_at IS NULL`.
