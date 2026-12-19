#pragma once
#include "libretro.h"
#include <cstdint>
#include <cstring>
#include <string>

// Copy callbacks immediately: the core can register a stack-local table.
class DiskControl {
    retro_disk_control_ext_callback api{};
    bool valid() const {
        return api.get_num_images && api.get_image_index && api.set_image_index &&
               api.get_eject_state && api.set_eject_state;
    }
public:
    bool install(const retro_disk_control_ext_callback* data) {
        api = data ? *data : retro_disk_control_ext_callback{};
        return valid();
    }
    bool install(const retro_disk_control_callback* data) {
        api = {};
        if (!data) return false;
        api.get_num_images = data->get_num_images;
        api.get_image_index = data->get_image_index;
        api.set_image_index = data->set_image_index;
        api.get_eject_state = data->get_eject_state;
        api.set_eject_state = data->set_eject_state;
        return valid();
    }
    unsigned count() const {
        const unsigned number = valid() ? api.get_num_images() : 0;
        return number <= 256 ? number : 0;
    }
    int current() const {
        const auto size = count();
        if (!size || api.get_eject_state()) return -1;
        const auto index = api.get_image_index();
        return index < size ? int(index) : -1;
    }
    std::string label(unsigned index) const {
        if (index >= count()) return {};
        std::string result = "Disk " + std::to_string(index + 1);
        for (auto read : {api.get_image_label, api.get_image_path}) {
            char buffer[1025]{};
            if (!read || !read(index, buffer, sizeof(buffer) - 1) || !*buffer) continue;
            std::string title(buffer);
            const auto cut = title.find_last_of("/\\");
            if (cut != std::string::npos) title.erase(0, cut + 1);
            if (!title.empty() && title != result) return result + " · " + title;
        }
        return result;
    }
    // PUAE snapshots omit the frontend's disk index. Append a small tag
    // to the snapshot so the state and matching disk are saved atomically.
    // Bind it to the relative image path, since a playlist can be reordered.
    std::string stateTag(unsigned index, const std::string& playlist) const {
        const auto size = count();
        if (size < 2 || index >= size) return {};
        std::string tag = "LRDISK1";
        tag.push_back(char(index));
        tag.push_back(char(size - 1));
        char path[1025]{};
        if (api.get_image_path && api.get_image_path(index, path, sizeof(path) - 1) && *path) {
            const std::string root = playlist.substr(0, playlist.find_last_of('/') + 1);
            std::string image(path);
            if (!root.empty() && image.compare(0,root.size(),root) == 0) image.erase(0,root.size());
            else image.erase(0, image.find_last_of("/\\") + 1);
            tag += image;
        }
        tag.push_back('\0');
        tag += label(index);
        return tag;
    }
    int savedIndex(const uint8_t* bytes, size_t length, const std::string& playlist) const {
        if (!bytes || length < 10 || std::memcmp(bytes, "LRDISK1", 7)) return -1;
        const unsigned index = bytes[7];
        const auto expected = stateTag(index,playlist);
        return expected.size()==length && !std::memcmp(bytes, expected.data(),length) ? int(index) : -1;
    }
    bool select(int64_t index) const {
        const auto size = count();
        if (index < 0 || index >= size) return false;
        const bool wasOpen = api.get_eject_state();
        const unsigned previous = api.get_image_index();
        if (!wasOpen && previous == unsigned(index)) return true;
        if (!wasOpen && (!api.set_eject_state(true) || !api.get_eject_state())) {
            if (api.get_eject_state()) api.set_eject_state(false);
            return false;
        }
        if (api.set_image_index(unsigned(index)) && api.get_image_index() == unsigned(index) &&
            api.set_eject_state(false) && current() == index) return true;

        // Reinsert the original disk on a failed swap if the drive allows it.
        if (api.get_eject_state() || api.set_eject_state(true)) {
            if (previous < size) api.set_image_index(previous);
            if (!wasOpen) api.set_eject_state(false);
        }
        return false;
    }
};
