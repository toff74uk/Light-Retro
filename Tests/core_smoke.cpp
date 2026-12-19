// Load a host libretro engine with the same core-option and disk tables as the app.
// Test inputs must be disposable local files: the drive emulators may write to them.
#include "CoreOptions.hpp"
#include "DiskControl.hpp"
#include <dlfcn.h>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>

static CoreOptions options;
static DiskControl disk;
static retro_keyboard_callback keyboard{};
static const char *firmware, *saves;
static unsigned frames, samples;
static void logMessage(retro_log_level level, const char *format, ...) {
    if (level < RETRO_LOG_WARN) return;
    va_list args;
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
}
static bool environment(unsigned command, void *data) {
    switch (command) {
        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
            *static_cast<const char**>(data) = firmware;
            return true;
        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
            *static_cast<const char**>(data) = saves;
            return true;
        case RETRO_ENVIRONMENT_GET_VARIABLE: {
            if (!data) return true;
            auto *option = static_cast<retro_variable*>(data);
            auto entry = options.definitions.find(option->key);
            option->value = entry == options.definitions.end() ? nullptr : entry->second.value.c_str();
            return option->value;
        }
        case RETRO_ENVIRONMENT_SET_VARIABLES:
            options.replace(static_cast<const retro_variable*>(data));
            return true;
        case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION:
            *static_cast<unsigned*>(data) = 2;
            return true;
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS:
            options.replace(static_cast<const retro_core_option_definition*>(data));
            return true;
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_INTL:
            return environment(RETRO_ENVIRONMENT_SET_CORE_OPTIONS, static_cast<retro_core_options_intl*>(data)->us);
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2:
            options.replace(static_cast<const retro_core_options_v2*>(data)->definitions);
            return false;
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2_INTL:
            return environment(RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2, static_cast<retro_core_options_v2_intl*>(data)->us);
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
            static_cast<retro_log_callback*>(data)->log = logMessage;
            return true;
        case RETRO_ENVIRONMENT_GET_CAN_DUPE:
            *static_cast<bool*>(data) = true;
            return true;
        case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS:
        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO:
        case RETRO_ENVIRONMENT_SET_GEOMETRY:
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT:
            return true;
        case RETRO_ENVIRONMENT_SET_KEYBOARD_CALLBACK:
            keyboard = *static_cast<retro_keyboard_callback*>(data);
            return true;
        case RETRO_ENVIRONMENT_GET_DISK_CONTROL_INTERFACE_VERSION:
            *static_cast<unsigned*>(data) = 1;
            return true;
        case RETRO_ENVIRONMENT_SET_DISK_CONTROL_EXT_INTERFACE:
            return disk.install(static_cast<retro_disk_control_ext_callback*>(data));
        default: return false;
    }
}
int main(int argc, char **argv) {
    if (argc != 5) return 2;
    firmware = argv[2];
    saves = argv[3];
    auto handle = dlopen(argv[1], RTLD_LOCAL | RTLD_NOW);
    if (!handle) { fprintf(stderr, "%s\n", dlerror()); return 3; }
#define LOAD(name) auto name = reinterpret_cast<decltype(&retro_##name)>(dlsym(handle,"retro_" #name)); if (!name) return 4
    LOAD(init); LOAD(deinit); LOAD(api_version); LOAD(set_environment);
    LOAD(set_video_refresh); LOAD(set_audio_sample); LOAD(set_audio_sample_batch);
    LOAD(set_input_poll); LOAD(set_input_state); LOAD(get_system_info);
    LOAD(get_system_av_info); LOAD(set_controller_port_device);
    LOAD(load_game); LOAD(unload_game); LOAD(run); LOAD(reset);
    LOAD(serialize_size); LOAD(serialize); LOAD(unserialize); LOAD(get_memory_data); LOAD(get_memory_size);
#undef LOAD
    if (api_version() != RETRO_API_VERSION) return 5;
    set_environment(environment);
    set_video_refresh([](const void *data, unsigned w, unsigned h, size_t pitch) {
        if (data && w && h && pitch >= w*2) ++frames;
    });
    set_audio_sample([](int16_t, int16_t) { ++samples; });
    set_audio_sample_batch([](const int16_t*, size_t count) { samples += count; return count; });
    set_input_poll([]() {});
    set_input_state([](unsigned, unsigned, unsigned, unsigned) -> int16_t { return 0; });
    init();
    retro_system_info info{};
    get_system_info(&info);
    retro_game_info game{};
    game.path = argv[4];
    std::vector<char> rom;
    if (!info.need_fullpath) {
        std::ifstream file(game.path, std::ios::binary);
        rom.assign(std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>());
        game.data = rom.data();
        game.size = rom.size();
    }
    if (!load_game(&game)) { deinit(); return 6; }
    for (int port = 0; port < 4; ++port) set_controller_port_device(port, RETRO_DEVICE_JOYPAD);
    retro_system_av_info av{};
    get_system_av_info(&av);
    for (int i = 0; i < 120; ++i) {
        if (keyboard.callback && (i == 25 || i == 29)) keyboard.callback(i == 25, RETROK_SPACE, 0, 0);
        run();
    }
    const bool bbc = std::string(info.library_name) == "b2";
    const bool multiDisk = std::string(game.path).find(".m3u") != std::string::npos;
    if ((bbc || multiDisk) && !keyboard.callback) return 8;
    if (multiDisk) {
        if (disk.count() != 2 || !disk.select(1)) return 9;
        run();
        if (disk.current() != 1 || !disk.select(0)) return 10;
        run();
    }
    const size_t bytes = serialize_size();
    if (bbc && bytes) return 11;
    if (!bbc) {
        if (!bytes || bytes > 128 * 1024 * 1024) return 12;
        std::vector<uint8_t> state(bytes);
        if (!serialize(state.data(), state.size())) return 13;
        run();
        if (!unserialize(state.data(), state.size())) return 14;
    }
    auto before = frames;
    reset();
    for (int i = 0; i < 15; ++i) run();
    printf("SMOKE %s %s, %u x %u @ %.3f, %.1f Hz, %u frames, %u samples, %u disks, %zu state bytes\n",
        info.library_name, info.library_version, av.geometry.base_width, av.geometry.base_height, av.timing.fps,
        av.timing.sample_rate, frames, samples, disk.count(), serialize_size());
    unload_game();
    deinit();
    dlclose(handle);
    return before && frames > before && samples ? 0 : 7;
}
