#pragma once

#include <cstdint>
#include <vector>

namespace builto {

/// Одна нота песни: высота в полутонах от основного тона певца, длительность в секундах, гласная и чем слог начинается.
struct Note {
    float pitch = 0.0F;   // полутона; пауза - NaN
    float beat = 0.5F;    // секунды
    int vowel = 0;        // 0 а, 1 о, 2 у, 3 э, 4 и, 5 - с закрытым ртом
    int start = 0;        // 0 без согласной, 1 звонкая (л, н), 2 выдох (х), 3 глухой удар (т, к), 4 тянется с прежней ноты
};

/// Каким голосом поют.
struct Singer {
    float root = 130.8F;    // основной тон, Гц
    float size = 1.0F;      // длина рта: женский голос - около 1.17, бас - 0.94
    float rough = 0.3F;     // хрипотца, 0..1
    float shake = 0.3F;     // дрожание на долгих нотах, полутона
    std::uint32_t seed = 1; // у каждого свои мелкие неточности
};

/// Пропеть. Отдаёт отсчёты 16 бит, один канал.
std::vector<std::int16_t> sing(const std::vector<Note>& notes, const Singer& who, int rate);

}  // namespace builto
