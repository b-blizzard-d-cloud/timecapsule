# Hands-on. Оцифровка записки с открытки через Amazon Rekognition DetectText

Цель занятия: получить текст записки с фотографии открытки, вызывая сервис из AWS CloudShell под временной ролью `ind-text-reader`, и проверить поведение сервиса при неверных входных данных и при нехватке прав. Каждый шаг ниже состоит из трёх частей: что ожидается, какая команда выполняется и какая независимая команда подтверждает результат. Такой порядок позволяет второму человеку повторить практику и сравнить свои значения с таблицей "ожидаю / получил".

Практика основана на руководстве AWS "Detecting text in an image" (Amazon Rekognition Developer Guide)[^1] и на описании операции `AssumeRole`[^2]. Сценарий, данные, способ вызова (байты файла из CloudShell, без S3), роли и проверки собственные.

## Что получится в конце

- Две IAM-роли с тегом `Lab=individual`: `ind-text-reader` (разрешено только `rekognition:DetectText`) и `ind-text-denied` (разрешено только `rekognition:DetectLabels`).
- Сессия CloudShell, в которой временные ключи роли лежат только в трёх переменных окружения и нигде не напечатаны и не сохранены.
- Файл `note.txt` с текстом открытки, JSON-ответ с уверенностью и координатами строк, картинка с рамками найденных строк.
- Результаты четырёх проверок "что будет, если": PDF вместо картинки, файл больше 5 МБ, фото без текста, роль без права `DetectText`.

## Перед началом

1. Регион консоли: `Europe (Frankfurt) eu-central-1`. Rekognition и CloudShell доступны в этом регионе.
2. Вход в консоль под IAM-пользователем (не под root: root не может выполнять `AssumeRole`), у которого есть права `iam:*` на роли и политики с префиксом `ind-`, а также `sts:AssumeRole` и `rekognition:*`. В моём аккаунте это пользователь `danametelska_student`.
3. Бюджет `ZeroSpend` включён (ЛР2). Стоимость практики: около 11 изображений, это около $0,011 по цене страницы тарифов[^3]; у моего аккаунта эту сумму покрывают кредиты плана FREE.
4. Время: около 45 минут.
5. Файлы практики. Все картинки нарисованы локально скриптом `scripts/make_samples.py`, реальных людей и персональных данных на них нет (имена и адрес вымышлены). Готовые файлы лежат в `evidence/samples/` репозитория.

| Файл | Содержимое | Назначение |
|---|---|---|
| `card_print.jpg` | открытка с четырьмя строками записки и адресом, печатный шрифт | основной сценарий |
| `card_hand.jpg` | та же записка, шрифт, имитирующий почерк, наклон 1,5 градуса, лёгкое размытие | сравнение уверенности |
| `card_blank.jpg` | пейзаж без текста | проверка "0 строк" |
| `note.pdf` | минимальный PDF (193 байта) | проверка формата |
| `card_long.png` | 130 слов | проверка лимита в 100 слов |
| `big_noise.png` | шум, 9 014 338 байт | проверка лимита 5 МБ |

> [!NOTE]
> Расходов практика почти не создаёт: Rekognition тарифицируется за изображение ($0,001 в группе 2 для первого миллиона в месяц)[^3], а IAM, STS и CloudShell бесплатны.

## Часть 1. Подготовка CloudShell

### Шаг 1. Откройте CloudShell и задайте регион

Нажмите значок `CloudShell` в верхней панели консоли (регион `eu-central-1`). Дождитесь приглашения. Выполните:

```bash
export AWS_REGION=eu-central-1 AWS_DEFAULT_REGION=eu-central-1
aws sts get-caller-identity --query Arn --output text
```

Ожидаю: ARN вида `arn:aws:iam::<ACCOUNT_ID>:user/<ваш пользователь>`. Эта строка содержит номер аккаунта, поэтому на скриншоте её закрашивают.

### Шаг 2. Получите файлы практики

```bash
git clone https://github.com/b-blizzard-d-cloud/timecapsule.git
cd timecapsule/docs/individual
ls -l evidence/samples
```

Ожидаю: шесть файлов из таблицы выше. Если репозиторий недоступен, загрузите файлы через `Actions` - `Upload files`. Независимая проверка размеров: `ls -l evidence/samples | awk '{print $5, $9}'`. Размер `big_noise.png` должен быть больше 5 242 880 байт, размер `card_print.jpg` меньше.

## Часть 2. Политики и роли

Этот раздел можно выполнить одной командой `bash scripts/setup.sh`: скрипт после каждого действия вызывает проверочную команду. Ниже те же действия по шагам.

### Шаг 3. Создайте политику `ind-text-reader-policy`

```bash
ACCT=$(aws sts get-caller-identity --query Account --output text)
aws iam create-policy --policy-name ind-text-reader-policy \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Sid":"OnlyDetectText","Effect":"Allow","Action":"rekognition:DetectText","Resource":"*"}]}' \
  --tags Key=Lab,Value=individual Key=Name,Value=ind-text-reader-policy \
  --query 'Policy.PolicyName' --output text
```

Независимая проверка:

```bash
aws iam get-policy-version --policy-arn "arn:aws:iam::$ACCT:policy/ind-text-reader-policy" \
  --version-id v1 --query 'PolicyVersion.Document.Statement[0].[Effect,Action]' --output text
```

Ожидаю: `Allow	rekognition:DetectText`. Ресурс политики равен `*`, потому что у `DetectText` нет ресурсов IAM, на которые можно сузить право.

### Шаг 4. Создайте контрольную политику `ind-text-denied-policy`

Команда аналогична шагу 3, но действие `rekognition:DetectLabels` и имя `ind-text-denied-policy`. Эта роль нужна только для проверки отказа в части 5. Проверка: `get-policy-version`, ожидаю `Allow	rekognition:DetectLabels`.

### Шаг 5. Создайте роли

Доверие даётся принципалам аккаунта; кто именно сможет войти, определяют их собственные права `sts:AssumeRole`.

```bash
TRUST=$(printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"arn:aws:iam::%s:root"},"Action":"sts:AssumeRole"}]}' "$ACCT")
for R in ind-text-reader ind-text-denied; do
  aws iam create-role --role-name "$R" --assume-role-policy-document "$TRUST" --max-session-duration 3600 \
    --tags Key=Lab,Value=individual Key=Name,Value="$R" --query 'Role.RoleName' --output text
  aws iam attach-role-policy --role-name "$R" --policy-arn "arn:aws:iam::$ACCT:policy/${R}-policy"
done
```

Независимые проверки:

```bash
aws iam list-attached-role-policies --role-name ind-text-reader --query 'AttachedPolicies[].PolicyName' --output text
aws iam list-role-tags --role-name ind-text-reader --query 'Tags[].[Key,Value]' --output text
```

Ожидаю: `ind-text-reader-policy`; теги `Lab individual` и `Name ind-text-reader`. Повторите проверки для `ind-text-denied`. Подождите около 10 секунд: роли в IAM становятся видны не мгновенно.

![c2_role_reader](evidence/console/c2_role_reader.png)

_Рисунок 2. Роль `ind-text-reader` в консоли IAM: доверие, политика, теги_

![Рисунок 3. Вывод scripts/setup.sh](evidence/terminal/t1_setup.png)

_Рисунок 3. Создание политик и ролей и проверки (scripts/setup.sh)_

## Часть 3. Вход в роль без сохранения ключей

### Шаг 6. Выполните assume-role так, чтобы ключи нигде не печатались

Ключи роли нельзя выводить на экран, записывать в `~/.aws`, в историю или в репозиторий. Поэтому вывод команды сразу разбирается `read` в переменные, а на экран идёт только код возврата.

```bash
read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN < <(aws sts assume-role \
  --role-arn "arn:aws:iam::$ACCT:role/ind-text-reader" --role-session-name ind-md \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
echo "код возврата: $?"
export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
```

Проверка 1 (кто я теперь):

```bash
aws sts get-caller-identity --query Arn --output text
```

Ожидаю: `arn:aws:sts::<ACCOUNT_ID>:assumed-role/ind-text-reader/ind-md`. Если показан `user/...`, переменные не подействовали и все дальнейшие результаты недействительны.

Проверка 2 (ключи только в окружении, без значений):

```bash
env | grep -c -E '^AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)='
grep -c -s 'aws_session_token' ~/.aws/credentials ~/.aws/config
```

Ожидаю: `3` и отсутствие совпадений в файлах. Аргумент `-c` печатает только число, значения переменных не раскрываются. Не используйте `env`, `set`, `echo $AWS_...` и `aws configure list` на глазах у других: эти команды могут показать ключи.

![Рисунок 4. Смена роли и проверки](evidence/terminal/t2_assume.png)

_Рисунок 4. assume-role без вывода ключей и две проверки_

## Часть 4. Оцифровка записки

### Шаг 7. DetectText для печатной открытки

```bash
aws rekognition detect-text --image-bytes fileb://evidence/samples/card_print.jpg > card_print.json; echo "код возврата: $?"
aws rekognition detect-text --image-bytes fileb://evidence/samples/card_print.jpg \
  --query "TextDetections[?Type=='LINE'].[Id,DetectedText,to_string(Confidence)]" --output text
```

Параметр `--image-bytes` с префиксом `fileb://` передаёт содержимое файла как байты. Форма `--image "Bytes=fileb://..."` не работает: CLI считает значение строкой base64 и сервис возвращает `InvalidImageFormatException`. Ожидаю: шесть строк `LINE` (четыре строки записки и две строки адреса), уверенность выше 99.

Независимая проверка 1: число и уверенность из сохранённого JSON.

```bash
python3 - <<'PY'
import json
t=json.load(open("card_print.json"))["TextDetections"]
l=[x for x in t if x["Type"]=="LINE"]
print("LINE:",len(l),"WORD:",sum(x["Type"]=="WORD" for x in t),"средняя уверенность: %.2f"%(sum(x["Confidence"] for x in l)/len(l)))
b=l[0]["Geometry"]["BoundingBox"]; print("bbox: left=%.3f top=%.3f width=%.3f height=%.3f"%(b["Left"],b["Top"],b["Width"],b["Height"]))
PY
```

Независимая проверка 2: сверка с эталонным текстом, который был напечатан на картинке. Команда использует `difflib` и четыре эталонные строки записки; ожидаю сходство 1.00 для каждой. Полный текст проверки находится в `scripts/run-checks.sh` (шаг 2.1).

Результат "оцифровки" в виде файла и его проверка:

```bash
aws rekognition detect-text --image-bytes fileb://evidence/samples/card_print.jpg \
  --query "TextDetections[?Type=='LINE'].DetectedText" --output text | tr '\t' '\n' > note.txt
wc -l < note.txt; cat note.txt
```

Ожидаю: `6` и текст записки. Координаты (`BoundingBox`) выражены в долях размера кадра: `Left=0,074` означает 7,4 % ширины.

![Рисунок 5. DetectText для печатной открытки](evidence/terminal/t3_detect_print.png)

_Рисунок 5. Строки записки, уверенность, bbox и сверка с эталоном_

![Рисунок 6. Рамки LINE на открытке](evidence/output/card_print_boxes.png)

_Рисунок 6. Рамки найденных строк, нарисованные по Geometry из ответа (scripts/draw_boxes.py)_

### Шаг 8. Сравнение с открыткой, набранной почерковым шрифтом и фильтр уверенности

```bash
aws rekognition detect-text --image-bytes fileb://evidence/samples/card_hand.jpg \
  --query "TextDetections[?Type=='LINE'].[DetectedText,to_string(Confidence)]" --output text
aws rekognition detect-text --image-bytes fileb://evidence/samples/card_hand.jpg \
  --filters 'WordFilter={MinConfidence=99}' --query "length(TextDetections[?Type=='WORD'])" --output text
```

Ожидаю: все шесть строк распознаны, уверенность каждой выше 99, а при `MinConfidence=99` слов не больше, чем без фильтра (получено: 23 без фильтра и 22 с фильтром). Важное замечание: `card_hand.jpg` нарисована шрифтом, а не настоящим почерком, поэтому этот шаг не доказывает качество чтения живого почерка (см. раздел "Когда не стоит использовать" в README).

![Рисунок 7. Почерковый шрифт и фильтр](evidence/terminal/t4_hand_filter.png)

_Рисунок 7. Сравнение уверенности и фильтр `MinConfidence=99`_

## Часть 5. Что будет, если

Для каждой проверки сначала записано ожидание, затем действие, затем фактический результат.

| № | Действие | Ожидаю | Команда-проверка |
|---|---|---|---|
| 5.1 | Фото без текста: `card_blank.jpg` | код возврата 0, `TextDetections` пуст | `... --query "length(TextDetections)"` даёт `0` |
| 5.2 | PDF вместо изображения: `note.pdf` | `InvalidImageFormatException` | код возврата `254` |
| 5.3 | Файл 9 МБ как байты: `big_noise.png` | отказ по размеру (лимит 5 МБ) | `ls -l` показывает 9 014 338 байт |
| 5.4 | 130 слов: `card_long.png` | не больше 100 `WORD` | `--query "length(TextDetections[?Type=='WORD'])"` |
| 5.5 | Роль `ind-text-denied` вызывает `DetectText` | `AccessDeniedException` | `iam simulate-principal-policy` даёт `implicitDeny` |

Команды 5.1-5.4 выполняются тем же образом, что в шаге 7 (подставьте имя файла). Для 5.5 войдите в другую роль:

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN < <(aws sts assume-role \
  --role-arn "arn:aws:iam::$ACCT:role/ind-text-denied" --role-session-name ind-md \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
aws sts get-caller-identity --query Arn --output text
aws rekognition detect-text --image-bytes fileb://evidence/samples/card_print.jpg
aws rekognition detect-labels --image-bytes fileb://evidence/samples/card_print.jpg --max-labels 3 --query "length(Labels)" --output text
```

Ожидаю: `assumed-role/ind-text-denied/ind-md`; `AccessDeniedException ... no identity-based policy allows the rekognition:DetectText action`; для `detect-labels` код 0 (контроль: роль работает, отказ относится именно к `DetectText`). Завершите сессию и проверьте её закрытие:

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
aws sts get-caller-identity --query Arn --output text   # снова user/...
env | grep -c -E '^AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)='   # 0
```

Независимая проверка отказа из исходной личности (не из роли):

```bash
aws iam simulate-principal-policy --policy-source-arn "arn:aws:iam::$ACCT:role/ind-text-denied" \
  --action-names rekognition:DetectText --query 'EvaluationResults[0].EvalDecision' --output text
```

Ожидаю `implicitDeny` (для `ind-text-reader` тот же вызов даёт `allowed`).

![Рисунок 8. Проверки входных данных](evidence/terminal/t5_whatif_input.png)

_Рисунок 8. Пустой результат, PDF, файл 9 МБ и 130 слов_

![Рисунок 9. Отказ в доступе](evidence/terminal/t6_whatif_denied.png)

_Рисунок 9. Роль без `rekognition:DetectText`, контроль `DetectLabels`, независимая проверка и закрытие сессии_

Результаты, полученные при подготовке этого руководства: п. 5.1 дал код 0 и ноль строк; п. 5.2 дал `InvalidImageFormatException`; п. 5.3 дал `ValidationException ... Member must have length less than or equal to 5242880` (проверка размера сработала до обращения к модели, а не `ImageTooLargeException`); п. 5.4 дал 100 слов при 130 на картинке; п. 5.5 дал `AccessDeniedException`.

## Проверка результата

Работа выполнена, если одновременно верно следующее.

1. `note.txt` содержит четыре строки записки и две строки адреса (`wc -l` даёт 6).
2. `aws sts get-caller-identity` внутри сессии показывает `assumed-role/ind-text-reader`, а после `unset` снова `user/...`.
3. Таблица части 5 заполнена фактическими значениями и совпадает с ожиданиями.
4. `grep -rEn '(ASIA|AKIA)[A-Z0-9]{16}' .` в каталоге репозитория ничего не находит.

## Удаление ресурсов

Практика создала только IAM-ресурсы. Бакетов, функций Lambda, групп журналов CloudWatch и коллекций Rekognition здесь нет, поэтому Tag Editor ресурсов не покажет (IAM он не перечисляет) и удаление выполняется явно. Автоматически: `bash scripts/teardown.sh`. Вручную:

```bash
for R in ind-text-reader ind-text-denied; do
  aws iam detach-role-policy --role-name "$R" --policy-arn "arn:aws:iam::$ACCT:policy/${R}-policy"
  aws iam delete-role --role-name "$R"
  aws iam delete-policy --policy-arn "arn:aws:iam::$ACCT:policy/${R}-policy"
done
```

Независимая проверка (ожидаю пустой вывод):

```bash
aws iam list-roles --query 'Roles[?starts_with(RoleName,`ind-text`)].RoleName' --output text
aws iam list-policies --scope Local --query 'Policies[?starts_with(PolicyName,`ind-text`)].PolicyName' --output text
```

Затем в `Resource Groups & Tag Editor` найдите ресурсы в регионе `eu-central-1` с тегом `Lab=individual` (ожидаю: ничего) и удалите локальные файлы `card_print.json` и `note.txt`. Через сутки откройте `Billing and Cost Management` и убедитесь, что по Rekognition нет неожиданных сумм: часть расходов отображается с задержкой.

[^1]: Amazon Web Services (2026). _Detecting text in an image_. Amazon Rekognition Developer Guide. Available at: https://docs.aws.amazon.com/rekognition/latest/dg/text-detecting-text-procedure.html

[^2]: Amazon Web Services (2026). _AssumeRole_. AWS Security Token Service API Reference. Available at: https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRole.html

[^3]: Amazon Web Services (2026). _Amazon Rekognition pricing_. Available at: https://aws.amazon.com/rekognition/pricing/
