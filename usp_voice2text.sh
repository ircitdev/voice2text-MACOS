#!/bin/bash

# Цвета для красивого вывода
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Глобальная переменная для выбранной модели
WHISPER_MODEL="medium"
OPENAI_API_KEY=""
OPENAI_PROXY=""

# Определение архитектуры Mac
ARCH=$(uname -m)
if [ "$ARCH" = "arm64" ]; then
    MAC_CHIP="Apple Silicon (M1/M2/M3/M4)"
    WHISPER_PACKAGE="mlx-whisper"
else
    MAC_CHIP="Intel"
    WHISPER_PACKAGE="openai-whisper"
fi

# Обработка прерывания (Ctrl+C)
cleanup() {
    echo -e "\n${RED}[!] Скрипт прерван пользователем. Очистка временных файлов...${NC}"
    # Удаляем любые оставшиеся временные аудиофайлы
    rm -f voice/*_temp_audio.wav
    exit 1
}
trap cleanup SIGINT

# ASCII Логотип
print_ascii_art() {
    echo -e "${BLUE}"
    cat << "EOF"
 _   _  _____  ____  _____  _____  _   _  _   _ __   __
| | | |/  ___||  _ \|  ___|/  ___|| | | || \ | |\ \ / /
| | | |\ `--. | |_) | |__  \ `--. | |_| ||  \| | \ V / 
| |_| | `--. \|  __/|  __|  `--. \|  _  || . ` |  | |  
 \___/ \____/ |_|   |___| \____/ |_| |_||_|\_|  |_|  

 _   _  _____  _____  _____  ____  _____  __   __ _____ 
| | | ||  _  ||_   _|/  __ \| ___||_   _| \ \ / /|_   _|
| | | || | | |  | |  | /  \/| |__   | |    \ V /   | |  
| | | || | | |  | |  | |    |  __|  | |    /   \   | |  
\ \_/ /\ \_/ / _| |_ | \__/\| |___  | |   / /^\ \  | |  
 \___/  \___/  \___/  \____/\____/  \_/   \/   \/  \_/  
EOF
    echo -e "${NC}"
    echo -e "${YELLOW}====================================================${NC}"
    echo -e "${GREEN} Автоматическая транскрибация аудио и видео в текст ${NC}"
    echo -e "${YELLOW}====================================================${NC}\n"
}

# Функция проверки наличия команд
check_command() {
    command -v "$1" >/dev/null 2>&1
}

# Выбор модели
choose_model() {
    echo -e "\n${BLUE}=== Выбор модели Whisper ===${NC}"
    echo "1) tiny   (очень быстрая, низкая точность, ~40 МБ)"
    echo "2) base   (быстрая, базовая точность, ~140 МБ)"
    echo "3) small  (баланс для английского, ~460 МБ)"
    echo "4) medium (РЕКОМЕНДУЕТСЯ для русского, ~1.5 ГБ)"
    echo "5) large  (максимальная точность, медленная, ~3 ГБ)"
    read -p "Введите номер модели (по умолчанию 4 - medium): " model_choice
    
    case $model_choice in
        1) WHISPER_MODEL="tiny" ;;
        2) WHISPER_MODEL="base" ;;
        3) WHISPER_MODEL="small" ;;
        5) WHISPER_MODEL="large" ;;
        *) WHISPER_MODEL="medium" ;;
    esac
    echo -e "${GREEN}[+] Будет использоваться модель: ${WHISPER_MODEL}${NC}"
}

# Функция настройки OpenAI для саммари
setup_openai() {
    echo -e "\n${BLUE}=== Дополнительно: Саммари текста (OpenAI) ===${NC}"
    read -p "Хотите автоматически создавать саммари транскрибаций через ChatGPT? (y/n): " use_openai
    if [[ "$use_openai" == "y" || "$use_openai" == "Y" ]]; then
        read -p "Введите ваш OpenAI API Key: " OPENAI_API_KEY
        if [ -n "$OPENAI_API_KEY" ]; then
            echo -e "${YELLOW}Пример прокси: log:pass@123.45.67.89:8080${NC}"
            echo -e "${GREEN}* Если у вас VPN, вы можете пропустить ввод proxy.${NC}"
            read -p "Укажите HTTP Proxy (или нажмите Enter для пропуска): " OPENAI_PROXY
            echo -e "${GREEN}[+] Настройки OpenAI сохранены на время сессии.${NC}"
        fi
    fi
}

# Функция отрисовки общего прогресс-бара
draw_batch_progress() {
    local current=$1
    local total=$2
    local bar_size=40
    local percent=$((current * 100 / total))
    local completed=$((bar_size * current / total))
    local remaining=$((bar_size - completed))
    
    echo -ne "${BLUE}Общий прогресс: ["
    for ((i=0; i<completed; i++)); do echo -ne "${GREEN}█${NC}"; done
    for ((i=0; i<remaining; i++)); do echo -ne "${BLUE}░${NC}"; done
    echo -e "${BLUE}] ${percent}%${NC}"
}

# Проверка и установка зависимостей
check_dependencies() {
    local missing_deps=0

    echo -e "${BLUE}[*] Проверка системы и компонентов...${NC}"
    echo -e "${YELLOW}Система: macOS на базе процессора ${GREEN}${MAC_CHIP}${NC}"
    
    if [ "$WHISPER_PACKAGE" = "mlx-whisper" ]; then
        echo -e "${YELLOW}Движок: ${GREEN}${WHISPER_PACKAGE}${YELLOW} (включено аппаратное ускорение GPU Apple)${NC}"
    else
        echo -e "${YELLOW}Движок: ${GREEN}${WHISPER_PACKAGE}${YELLOW} (режим CPU)${NC}"
    fi
    echo ""

    if ! check_command brew; then
        echo -e "${RED}[-] Homebrew не установлен.${NC}"
        missing_deps=1
    fi

    if ! check_command ffmpeg; then
        echo -e "${RED}[-] FFmpeg не установлен.${NC}"
        missing_deps=1
    fi

    if ! check_command python3; then
        echo -e "${RED}[-] Python 3 не установлен.${NC}"
        missing_deps=1
    fi

    # Проверяем наличие виртуального окружения
    if [ ! -d ".venv" ]; then
         echo -e "${RED}[-] Виртуальное окружение Python не найдено.${NC}"
         missing_deps=1
    fi

    if [ $missing_deps -eq 1 ]; then
        echo ""
        read -p "Установить недостающее ПО и подготовить базу? (y/n): " install_choice
        if [[ "$install_choice" == "y" || "$install_choice" == "Y" ]]; then
            install_dependencies
        else
            echo -e "${RED}Для работы скрипта необходимо установить все зависимости. Выход.${NC}"
            exit 1
        fi
    else
        echo -e "${GREEN}[+] Все необходимые компоненты системы установлены.${NC}"
        choose_model
        setup_openai
    fi
}

# Установка зависимостей
install_dependencies() {
    echo -e "\n${BLUE}[*] Начинаем установку...${NC}"

    # Homebrew
    if ! check_command brew; then
        echo -e "${YELLOW}Устанавливаем Homebrew...${NC}"
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
        if [ -x "/opt/homebrew/bin/brew" ]; then
            eval "$(/opt/homebrew/bin/brew shellenv)"
        elif [ -x "/usr/local/bin/brew" ]; then
            eval "$(/usr/local/bin/brew shellenv)"
        fi
    fi

    # FFmpeg
    if ! check_command ffmpeg; then
        echo -e "${YELLOW}Устанавливаем FFmpeg...${NC}"
        brew install ffmpeg
    fi

    # Python
    if ! check_command python3; then
        echo -e "${YELLOW}Устанавливаем Python 3...${NC}"
        brew install python
    fi

    # Виртуальное окружение
    if [ ! -d ".venv" ]; then
        echo -e "${YELLOW}Создаем виртуальное окружение Python...${NC}"
        python3 -m venv .venv
    fi

    echo -e "${YELLOW}Устанавливаем нейросеть и модули для саммари (${WHISPER_PACKAGE}, openai)...${NC}"
    source .venv/bin/activate
    
    # Установка нужного пакета в зависимости от процессора + openai & httpx для прокси
    if [ "$WHISPER_PACKAGE" = "mlx-whisper" ]; then
        pip install -U mlx-whisper huggingface_hub openai httpx
    else
        pip install -U openai-whisper setuptools-rust openai httpx
    fi

    echo -e "\n${GREEN}[+] ПО успешно установлено!${NC}"

    choose_model
    setup_openai

    # Предложение скачать модель заранее
    echo ""
    read -p "Скачать выбранную базу (${WHISPER_MODEL}) сейчас? (y/n): " dl_choice
    if [[ "$dl_choice" == "y" || "$dl_choice" == "Y" ]]; then
        echo -e "${YELLOW}Загружаем модель. Это может занять время...${NC}"
        
        if [ "$WHISPER_PACKAGE" = "mlx-whisper" ]; then
            local mlx_model="mlx-community/whisper-${WHISPER_MODEL}"
            if [ "$WHISPER_MODEL" = "large" ]; then
                mlx_model="mlx-community/whisper-large-v3"
            fi
            python3 -c "from huggingface_hub import snapshot_download; snapshot_download(repo_id='${mlx_model}')"
        else
            python3 -c "import whisper; whisper.load_model('${WHISPER_MODEL}')"
        fi
        
        echo -e "${GREEN}[+] Модель успешно скачана!${NC}"
    fi
}

# Активация окружения и подготовка папок
setup_workspace() {
    source .venv/bin/activate

    if [ ! -d "voice" ]; then
        mkdir voice
        echo -e "${BLUE}[*] Создана папка 'voice'. Поместите туда ваши аудио/видео файлы.${NC}"
    fi

    if [ ! -d "text" ]; then
        mkdir text
        echo -e "${BLUE}[*] Создана папка 'text'. Сюда будут сохраняться результаты.${NC}"
    fi
}

# Основной процесс обработки файлов
process_files() {
    shopt -s nullglob
    local files=(voice/*)
    shopt -u nullglob

    # Фильтруем файлы (исключаем временные, если они случайно остались)
    local valid_files=()
    for f in "${files[@]}"; do
        if [[ ! "$f" == *"_temp_audio.wav" ]]; then
            valid_files+=("$f")
        fi
    done

    local total_files=${#valid_files[@]}
    local current_file=0

    if [ $total_files -eq 0 ]; then
        echo -e "\n${YELLOW}Папка 'voice' пуста. Пожалуйста, добавьте туда медиафайлы и запустите скрипт снова.${NC}"
        exit 0
    fi

    echo -e "\n${BLUE}[*] Найдено файлов для обработки: ${total_files}${NC}"

    for file in "${valid_files[@]}"; do
        if [ -f "$file" ]; then
            ((current_file++))
            
            local filename=$(basename -- "$file")
            local extension="${filename##*.}"
            local name="${filename%.*}"
            local target_file="$file"
            local is_converted=0
            local transcription_success=0

            extension=$(echo "$extension" | tr '[:upper:]' '[:lower:]')

            echo -e "\n${YELLOW}====================================================${NC}"
            echo -e "${GREEN}>>> ФАЙЛ ${current_file} ИЗ ${total_files} <<<${NC}"
            draw_batch_progress $((current_file - 1)) $total_files
            echo -e "${BLUE}Обработка: ${filename}${NC}"
            echo -e "${YELLOW}----------------------------------------------------${NC}"

            # Проверка: если текст уже есть, пропускаем (функция возобновления)
            if [ -f "text/${name}.txt" ]; then
                echo -e "${GREEN}[+] Текст для '${filename}' уже существует в папке 'text'. Пропускаем...${NC}"
                transcription_success=1
            else
                # Оптимизация: конвертируем в WAV (16kHz, mono) и видео, и "тяжелые" аудиоформаты
                if [[ "$extension" =~ ^(mp4|mov|mkv|avi|flv|wmv|m4v|mp3|m4a|aac|ogg|flac)$ ]]; then
                    echo -e "${YELLOW}[*] Оптимизация медиафайла для нейросети...${NC}"
                    target_file="voice/${name}_temp_audio.wav"
                    ffmpeg -i "$file" -ar 16000 -ac 1 -c:a pcm_s16le "$target_file" -y -loglevel error
                    
                    if [ $? -eq 0 ]; then
                        is_converted=1
                    else
                        echo -e "${RED}[-] Ошибка при конвертации FFmpeg. Попытка прямой обработки...${NC}"
                        target_file="$file"
                    fi
                fi

                echo -e "${YELLOW}[*] Идет транскрибация (Модель: ${WHISPER_MODEL}, Движок: ${WHISPER_PACKAGE})...${NC}"
                
                # --- ЗАПУСК НЕЙРОСЕТИ В ЗАВИСИМОСТИ ОТ ВЫБРАННОГО ПАКЕТА ---
                if [ "$WHISPER_PACKAGE" = "mlx-whisper" ]; then
                    local mlx_model="mlx-community/whisper-${WHISPER_MODEL}"
                    if [ "$WHISPER_MODEL" = "large" ]; then
                        mlx_model="mlx-community/whisper-large-v3"
                    fi

                    # Встроенный Python-скрипт для запуска mlx-whisper и корректного сохранения в TXT
                    python3 -c "
import mlx_whisper
import sys

audio_file = sys.argv[1]
output_file = sys.argv[2]
model = sys.argv[3]

try:
    result = mlx_whisper.transcribe(audio_file, path_or_hf_repo=model, language='ru')
    with open(output_file, 'w', encoding='utf-8') as f:
        for segment in result['segments']:
            f.write(segment['text'].strip() + '\n')
    sys.exit(0)
except Exception as e:
    print(f'Ошибка MLX Whisper: {e}')
    sys.exit(1)
" "$target_file" "text/${name}.txt" "$mlx_model"

                    if [ $? -eq 0 ]; then
                        echo -e "${GREEN}[+] Готово! Текст сохранен в: text/${name}.txt${NC}"
                        transcription_success=1
                    else
                        echo -e "${RED}[-] Произошла ошибка при транскрибации ${filename}${NC}"
                    fi

                else
                    # Оригинальный openai-whisper
                    whisper "$target_file" --model "$WHISPER_MODEL" --language ru --output_dir text --output_format txt --verbose False

                    if [ $? -eq 0 ]; then
                        echo -e "${GREEN}[+] Готово! Текст сохранен в: text/${name}.txt${NC}"
                        transcription_success=1
                    else
                        echo -e "${RED}[-] Произошла ошибка при транскрибации ${filename}${NC}"
                    fi
                fi
                # -----------------------------------------------------------
            fi

            # --- ГЕНЕРАЦИЯ САММАРИ ЧЕРЕЗ OPENAI ---
            if [ $transcription_success -eq 1 ] && [ -n "$OPENAI_API_KEY" ]; then
                # Проверка: если саммари уже есть, не делаем повторно
                if [ -f "text/${name}_summary.txt" ]; then
                     echo -e "${GREEN}[+] Саммари для '${filename}' уже существует. Пропускаем...${NC}"
                else
                    echo -e "${YELLOW}[*] Отправка текста в OpenAI (gpt-4o-mini) для создания саммари...${NC}"
                    
                    export OPENAI_API_KEY="$OPENAI_API_KEY"
                    export OPENAI_PROXY="$OPENAI_PROXY"

                    python3 -c "
import os, sys
try:
    from openai import OpenAI
    import httpx
except ImportError:
    print('Библиотеки openai или httpx не установлены. Саммари пропущено.')
    sys.exit(1)

api_key = os.environ.get('OPENAI_API_KEY')
proxy_str = os.environ.get('OPENAI_PROXY')
input_file = sys.argv[1]
output_file = sys.argv[2]

try:
    with open(input_file, 'r', encoding='utf-8') as f:
        text = f.read()

    if not text.strip():
        sys.exit(0)

    http_client = None
    if proxy_str:
        proxy_url = f'http://{proxy_str}'
        http_client = httpx.Client(proxy=proxy_url)

    client = OpenAI(api_key=api_key, http_client=http_client)
    response = client.chat.completions.create(
        model='gpt-4o-mini',
        messages=[
            {'role': 'system', 'content': 'Сделай подробное, структурированное саммари следующего текста. Выдели ключевые мысли, решения и важные детали. Отвечай на русском языке.'},
            {'role': 'user', 'content': text}
        ]
    )
    
    with open(output_file, 'w', encoding='utf-8') as f:
        f.write(response.choices[0].message.content)
        
    sys.exit(0)
except Exception as e:
    print(f'Ошибка API OpenAI: {e}')
    sys.exit(1)
" "text/${name}.txt" "text/${name}_summary.txt"

                    if [ $? -eq 0 ]; then
                        echo -e "${GREEN}[+] Саммари сохранено в: text/${name}_summary.txt${NC}"
                    else
                        echo -e "${RED}[-] Не удалось создать саммари для ${filename}${NC}"
                    fi
                fi
            fi
            # -----------------------------------------------------------

            # Удаляем временный аудиофайл
            if [ $is_converted -eq 1 ]; then
                rm -f "$target_file"
            fi
        fi
    done
    
    echo -e "\n${YELLOW}====================================================${NC}"
    draw_batch_progress $total_files $total_files
    echo -e "${GREEN}Все задачи завершены! Проверьте папку 'text'.${NC}"
}

# --- ЗАПУСК ---
print_ascii_art
check_dependencies
setup_workspace
process_files