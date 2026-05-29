#ifndef RECORDER_H
#define RECORDER_H
int recorder_start(const char *output_path);
int recorder_start_with_bitrate(const char *output_path, int bitrate);
void recorder_stop(void);
int recorder_is_recording(void);
double recorder_get_duration_seconds(void);
char* recorder_get_error(void);
void recorder_free_string(char *str);
int recorder_check_permission(void);
int recorder_request_permission(void);
#endif
