#!/bin/bash
# clip_play.sh PICTURES_DIR MIX.wav OUT.mp4 [height [width [crf]]]   the self-played stretch as a video: without the first three pictures (the lens finds its place), faded in and out
S=${FILM_WORK:?the folder that holds tz and gm}; d=$1; m=$2; o=$3; W=${4:-1280}; H=${5:-536}; q=${6:-17}; F=3; n=$(ls $d/a_*.png | wc -l); L=$(python3 -c "print(($n-$F)/24.)"); e=$(python3 -c "print(($n-$F)/24.-.95)")
ffmpeg -y -v error -framerate 24 -start_number $F -i $d/a_%04d.png -ss $(python3 -c "print($F/24.)") -i $m -vf "scale=$W:$H:flags=lanczos:out_color_matrix=bt709:out_range=tv,fade=t=in:st=0:d=0.35,fade=t=out:st=$e:d=0.9,format=yuv420p" -c:v libx264 -crf $q -preset slow -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -c:a aac -b:a 192k -af "afade=t=in:st=0:d=0.3,afade=t=out:st=$e:d=0.9" -t $L -movflags +faststart $o
ls -la $o; ffprobe -v error -show_entries stream=codec_name,width,height,nb_frames,duration -of csv=p=0 $o
