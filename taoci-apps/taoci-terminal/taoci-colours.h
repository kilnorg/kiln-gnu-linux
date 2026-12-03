#pragma once
#include <stdbool.h>
struct config;
bool taoci_detect_dark(void);
void taoci_colours_apply(struct config *conf, bool dark);
