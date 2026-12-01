#!/usr/bin/env bash

set -u

video_ext='mkv|mp4|m4v|avi|mov|webm|wmv|flv|ts|m2ts|mts|mpg|mpeg|ogv|3gp'
audio_ext='mka|mp3|flac|aac|ac3|eac3|dts|thd|opus|ogg|oga|m4a|wav|wv'
sub_ext='srt|ass|ssa|vtt|sub|idx|sup|smi'

notify() {
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a mpv -i mpv "mpv" "$1"
    else
        echo "$1" >&2
    fi
}

videos=()
audios=()
subs=()

shopt -s nocasematch
for f in "$@"; do
    ext="${f##*.}"
    if   [[ $ext =~ ^($video_ext)$ ]]; then videos+=("$f")
    elif [[ $ext =~ ^($audio_ext)$ ]]; then audios+=("$f")
    elif [[ $ext =~ ^($sub_ext)$   ]]; then subs+=("$f")
    fi
done

filtered=()
for s in "${subs[@]}"; do
    if [[ ${s##*.} == sub ]]; then
        base="${s%.*}"
        skip=0
        for t in "${subs[@]}"; do
            [[ ${t,,} == "${base,,}.idx" ]] && { skip=1; break; }
        done
        (( skip )) && continue
    fi
    filtered+=("$s")
done
subs=("${filtered[@]}")
shopt -u nocasematch

if (( ${#videos[@]} != 1 )); then
    notify "Нужно выбрать ровно один видеофайл (выбрано: ${#videos[@]})."
    exit 1
fi
if (( ${#audios[@]} == 0 && ${#subs[@]} == 0 )); then
    notify "Не выбраны ни аудиодорожки, ни субтитры."
    exit 1
fi

video="${videos[0]}"

count_streams() {
    ffprobe -v error -select_streams "$1" -show_entries stream=index \
        -of csv=p=0 "$video" 2>/dev/null | grep -c .
}
have_ffprobe=0
command -v ffprobe >/dev/null 2>&1 && have_ffprobe=1

args=(--force-window=immediate)

for a in "${audios[@]}"; do
    args+=("--audio-file=$a")
done
if (( ${#audios[@]} && have_ffprobe )); then
    args+=("--aid=$(( $(count_streams a) + 1 ))")
fi

for s in "${subs[@]}"; do
    args+=("--sub-file=$s")
done
if (( ${#subs[@]} && have_ffprobe )); then
    args+=("--sid=$(( $(count_streams s) + 1 ))")
fi

exec mpv "${args[@]}" -- "$video"
