#include "builto_voice.hpp"

#include "builto/song.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <cstring>
#include <limits>

namespace builto::bridge {

godot::PackedByteArray BuiltoVoice::sing(const godot::PackedFloat32Array& notes,
                                         const godot::PackedFloat32Array& who, int seed, int rate) {
    godot::PackedByteArray out;
    if (who.size() < 4 || rate < 8000) {
        return out;
    }
    std::vector<Note> song;
    for (std::int64_t i = 0; i + 3 < notes.size(); i += 4) {
        Note n;
        n.pitch = notes[i] >= 900.0F ? std::numeric_limits<float>::quiet_NaN() : notes[i];
        n.beat = notes[i + 1];
        n.vowel = static_cast<int>(notes[i + 2]);
        n.start = static_cast<int>(notes[i + 3]);
        song.push_back(n);
    }
    const auto wave =
        builto::sing(song, Singer{who[0], who[1], who[2], who[3], static_cast<std::uint32_t>(seed)}, rate);
    out.resize(static_cast<std::int64_t>(wave.size() * 2));
    std::memcpy(out.ptrw(), wave.data(), wave.size() * 2);
    return out;
}

void BuiltoVoice::_bind_methods() {
    godot::ClassDB::bind_static_method("BuiltoVoice",
                                       godot::D_METHOD("sing", "notes", "who", "seed", "rate"),
                                       &BuiltoVoice::sing);
}

} // namespace builto::bridge
