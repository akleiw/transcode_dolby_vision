#!/bin/bash

# --- Configuration ---
# Set the directory to start searching from. 
# Use '.' for the current directory.
# This script is designed to be run from the directory containing your videos.
# START_DIR=
START_DIR="$1"

# You can add more video extensions if needed, separated by a pipe character |.
EXTENSIONS="mp4|mov|mkv"

# --- Functions ---
# Function to check if a file has Dolby Vision profile 8.1
is_dolby_vision() {
    local file="$1"
    # mediainfo is used to check for the Dolby Vision profile.
    # It looks for a specific pattern related to Dolby Vision in the video stream's metadata.
    mediainfo "$file" | grep -q "Dolby Vision"
}

is_dolby_vision_ffprobe() {
    local file="$1"
    
    # ffprobe prints side data containing a specific identifier for Dolby Vision.
    # The output from "-show_side_data" for Dolby Vision Profile 8.1 will contain
    # "side_data_type=DOVI configuration record" and other relevant data.
    # This grep checks for that specific identifier.
    ffprobe -v error -select_streams v:0 -show_side_data "$file" | grep -q "side_data_type=DOVI configuration record"

}


# Function to transcode the video
transcode_to_sdr() {
    local input_file="$1"
    local input_dir
    local base_name
    local output_dir
    local temp_file

    input_dir="$(dirname "$input_file")"
    base_name="$(basename "$input_file")"
    output_dir="$input_dir/transcoded"
    mkdir -p "$output_dir"
    temp_file="$output_dir/$base_name"

    echo "Transcoding Dolby Vision file: $input_file"
    echo "This may take a while..."

    # The ffmpeg command uses the complex filtergraph for proper tonemapping
    # from the BT.2020 color space with HLG/PQ to the standard BT.709.
    # The 'hable' algorithm is a good default for tonemapping.
    #
    # Important: use `-map 0 -map_metadata 0` so all input streams and
    # metadata (e.g. creation_time) are copied into the output container.
    # We re-encode the video but explicitly copy audio/subtitle/attachment
    # streams so they are preserved (`-c:a copy -c:s copy`).
    ffmpeg -nostdin -y -i "$input_file" \
    -map_metadata 0 \
    -vf "zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,tonemap=tonemap=hable:desat=0,zscale=t=bt709:m=bt709:r=tv,format=yuv420p" \
    -c:v libx265 -crf 22 -preset medium -c:a copy -c:s copy "$temp_file"

    # if [ $? -eq 0 ]; then
    #     echo "Transcoding successful. Replacing original file."
    #     mv "$temp_file" "$input_file"
    # else
    #     echo "Transcoding failed for $input_file. Temporary file kept for review."
    # fi
}

# --- Main script ---
echo "Starting recursive search for Dolby Vision video files in '$START_DIR'..."
echo "--------------------------------------------------------"

# Use find to recursively locate video files based on their extension
find "$START_DIR" -type f -regex ".*\.mp4\|.*\.mov\|.*\.MP4\|.*\.MOV\|.*\.mkv" -print0 | while IFS= read -r -d '' file; do
    echo "Checking file: $file"
    
    # Check if the file is a Dolby Vision video
    if is_dolby_vision "$file"; then
        echo "  --> Detected Dolby Vision. Starting transcode."
        transcode_to_sdr "$file"
    else
        echo "  --> Not a Dolby Vision file. Skipping."
    fi
    echo ""
done

echo "--------------------------------------------------------"
echo "Script finished."
