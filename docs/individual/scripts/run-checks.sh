#!/usr/bin/env bash
# Практика целиком: роль через assume-role (ключи только в переменных окружения), DetectText, проверки.
# Каждый шаг: ожидание -> действие -> независимая проверка. Вывод assume-role нигде не печатается.
# Запуск: AWS_PROFILE=<профиль> bash scripts/run-checks.sh [каталог_samples] [каталог_out]
export AWS_REGION=eu-central-1 AWS_DEFAULT_REGION=eu-central-1
S=${1:-evidence/samples}; OUT=${2:-out}; mkdir -p "$OUT"
ACCT=$(aws sts get-caller-identity --query Account --output text)
H() { printf '\n[%s] %s\n' "$1" "$2"; }
assume() {   # assume <роль>: три значения сразу в переменные, на экран ничего не идёт
  read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN < <(aws sts assume-role \
    --role-arn "arn:aws:iam::$ACCT:role/$1" --role-session-name "ind-md" \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
}
back() { unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN; }
detect() { aws rekognition detect-text --image-bytes "fileb://$1" "${@:2}"; }

H 1.1 "Кто я до смены роли (ожидаю: user/... исходный пользователь)"
aws sts get-caller-identity --query Arn --output text
H 1.2 "assume-role в ind-text-reader (вывод скрыт)"
assume ind-text-reader; echo "код возврата: $?"
H 1.3 "Проверка 1: кто я теперь (ожидаю: assumed-role/ind-text-reader/ind-md)"
aws sts get-caller-identity --query Arn --output text
H 1.4 "Проверка 2: ключи есть только в окружении, значения не печатаются (ожидаю: 3 переменные, в ~/.aws нет сессионных ключей)"
env | grep -c -E '^AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)='
grep -c -s 'aws_session_token' ~/.aws/credentials ~/.aws/config | grep -v ':0' || echo "aws_session_token в файлах конфигурации: 0"

H 2.1 "DetectText: печатная открытка (ожидаю: >=4 LINE, средняя уверенность >95)"
detect "$S/card_print.jpg" > "$OUT/card_print.json"; echo "код возврата: $?"
echo "-- строки (LINE) и уверенность:"
aws rekognition detect-text --image-bytes "fileb://$S/card_print.jpg" --query "TextDetections[?Type=='LINE'].[Id,DetectedText,to_string(Confidence)]" --output text
echo "-- проверка: счётчики из сохранённого JSON (LINE, WORD)"
python3 - "$OUT/card_print.json" <<'PY'
import json,sys
t=json.load(open(sys.argv[1]))["TextDetections"]
print("LINE:",sum(x["Type"]=="LINE" for x in t),"WORD:",sum(x["Type"]=="WORD" for x in t))
l=[x for x in t if x["Type"]=="LINE"]
print("средняя уверенность LINE: %.2f" % (sum(x["Confidence"] for x in l)/len(l)))
b=l[0]["Geometry"]["BoundingBox"]
print("bbox первой строки (доли кадра): left=%.3f top=%.3f width=%.3f height=%.3f" % (b["Left"],b["Top"],b["Width"],b["Height"]))
PY
echo "-- проверка: сверка с эталонным текстом (difflib, эталон из make_samples.py)"
python3 - "$OUT/card_print.json" <<'PY'
import json,sys,difflib
ref=["Draga Ana,","Multumesc pentru vara de la Sinaia.","Deschide capsula in 2030, la ziua ta.","Cu drag, Elena"]
got=[x["DetectedText"] for x in json.load(open(sys.argv[1]))["TextDetections"] if x["Type"]=="LINE"]
for r in ref:
    m=max(difflib.SequenceMatcher(None,r,g).ratio() for g in got)
    print("%-42s сходство %.2f" % (r,m))
PY
H 2.2 "Результат в виде текстового файла (оцифровка)"
aws rekognition detect-text --image-bytes "fileb://$S/card_print.jpg" --query "TextDetections[?Type=='LINE'].DetectedText" --output text | tr '\t' '\n' > "$OUT/note.txt"
echo "-- проверка: wc -l и содержимое"; wc -l < "$OUT/note.txt"; cat "$OUT/note.txt"

H 3.1 "DetectText: открытка шрифтом, имитирующим почерк (ожидаю: уверенность ниже, возможны ошибки в словах)"
detect "$S/card_hand.jpg" > "$OUT/card_hand.json"; echo "код возврата: $?"
aws rekognition detect-text --image-bytes "fileb://$S/card_hand.jpg" --query "TextDetections[?Type=='LINE'].[DetectedText,to_string(Confidence)]" --output text
H 3.2 "Фильтр: WordFilter MinConfidence=99 (ожидаю: слов не больше, чем без фильтра)"
a=$(aws rekognition detect-text --image-bytes "fileb://$S/card_hand.jpg" --query "length(TextDetections[?Type=='WORD'])" --output text)
b=$(aws rekognition detect-text --image-bytes "fileb://$S/card_hand.jpg" --filters 'WordFilter={MinConfidence=99}' --query "length(TextDetections[?Type=='WORD'])" --output text)
echo "WORD без фильтра: $a; WORD с MinConfidence=99: $b"

H 4.1 "Что будет, если: фото без текста (ожидаю: код 0, TextDetections = [] , 0 строк, не ошибка)"
detect "$S/card_blank.jpg" > "$OUT/card_blank.json"; echo "код возврата: $?"
aws rekognition detect-text --image-bytes "fileb://$S/card_blank.jpg" --query "length(TextDetections)" --output text
H 4.2 "Что будет, если: PDF вместо изображения (ожидаю: InvalidImageFormatException)"
detect "$S/note.pdf" 2>&1 | head -3; echo "код возврата: ${PIPESTATUS[0]}"
H 4.3 "Что будет, если: файл 9 MB как bytes (ожидаю: отказ по размеру)"
ls -l "$S/big_noise.png" | awk '{print "размер файла, байт:", $5}'
detect "$S/big_noise.png" 2>&1 | head -3; echo "код возврата: ${PIPESTATUS[0]}"
H 4.4 "Что будет, если: 130 слов на открытке (ожидаю: не больше 100 WORD)"
aws rekognition detect-text --image-bytes "fileb://$S/card_long.png" --query "[length(TextDetections[?Type=='WORD']),length(TextDetections[?Type=='LINE'])]" --output text

H 5.1 "Что будет, если: роль без rekognition:DetectText"
back; assume ind-text-denied
echo "-- проверка личности (ожидаю: assumed-role/ind-text-denied/ind-md)"
aws sts get-caller-identity --query Arn --output text
echo "-- ожидаю: AccessDeniedException на DetectText"
detect "$S/card_print.jpg" 2>&1 | head -3; echo "код возврата: ${PIPESTATUS[0]}"
echo "-- контроль: DetectLabels этой же ролью разрешён (ожидаю: код 0)"
aws rekognition detect-labels --image-bytes "fileb://$S/card_print.jpg" --max-labels 3 --query "length(Labels)" --output text; echo "код возврата: $?"
back
H 5.2 "Независимая проверка отказа: simulate-principal-policy от исходной личности"
for R in ind-text-reader ind-text-denied; do
  printf '%s -> ' "$R"
  aws iam simulate-principal-policy --policy-source-arn "arn:aws:iam::$ACCT:role/$R" --action-names rekognition:DetectText \
    --query 'EvaluationResults[0].EvalDecision' --output text
done
H 6.1 "Сессия закрыта (ожидаю: снова user/..., переменных 0)"
aws sts get-caller-identity --query Arn --output text
env | grep -c -E '^AWS_(ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)=' 
echo "итого вызовов DetectText: см. журнал"
