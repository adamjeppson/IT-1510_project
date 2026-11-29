#!/bin/bash

# Temporary paths used to test Holly's sections
source_dir="/home/student/group_project/test_source"
backup_dir="/home/student/group_project/backup0"
log_file="${backup_dir}/rsync-output.txt"

# Make sure the backup directory exists
mkdir -p "$backup_dir"

# Record the starting time in both the text file and system journal
start_time=$(date '+%F %T')

# Break the hard link to yesterday's log before creating today's log
rm -f "$log_file"

echo "Backup started: $start_time" > "$log_file"
logger -t group-backup "Backup started at $start_time"

# Run rsync and append its verbose output and errors to the text file
rsync -av "$source_dir/" "$backup_dir/" >> "$log_file" 2>&1
rsync_status=$?

# Record whether rsync succeeded or failed
if [ "$rsync_status" -eq 0 ]; then
    echo "Backup result: SUCCESS" >> "$log_file"
    logger -t group-backup "Backup completed successfully"
else
    echo "Backup result: FAILED with exit code $rsync_status" >> "$log_file"
    logger -t group-backup "Backup failed with exit code $rsync_status"
fi

# Record the finishing time
finish_time=$(date '+%F %T')
echo "Backup finished: $finish_time" >> "$log_file"
logger -t group-backup "Backup finished at $finish_time"

exit "$rsync_status"
