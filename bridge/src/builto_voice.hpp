#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

namespace builto::bridge {

/// Голос поющего: песню складывает игра, а звук из неё лепят здесь, в рабочем потоке.
class BuiltoVoice : public godot::RefCounted {
    GDCLASS(BuiltoVoice, godot::RefCounted)

public:
    /// notes - по четыре числа на ноту: полутона от основного тона (от 900 - пауза), секунды,
    /// гласная, начало слога, см. builto::Note. who - основной тон, Гц, длина рта, хрипотца,
    /// дрожание. Отдаёт отсчёты 16 бит.
    static godot::PackedByteArray sing(const godot::PackedFloat32Array& notes,
                                       const godot::PackedFloat32Array& who, int seed, int rate);

protected:
    static void _bind_methods();
};

} // namespace builto::bridge
