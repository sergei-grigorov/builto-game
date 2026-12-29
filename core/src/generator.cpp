#include "builto/generator.hpp"

#include "builto/noise.hpp"

#include <algorithm>
#include <cmath>

namespace builto {
namespace {

constexpr Rgb hex(std::uint32_t v) {
    return {static_cast<float>((v >> 16U) & 255U) / 255.0F,
            static_cast<float>((v >> 8U) & 255U) / 255.0F, static_cast<float>(v & 255U) / 255.0F};
}
Rgb mix(Rgb a, Rgb b, float t) {
    return {lerp(a.r, b.r, t), lerp(a.g, b.g, t), lerp(a.b, b.b, t)};
}

} // namespace

Rgb material_color(Mat m) {
    switch (m) {
    case M_TURF:
        return hex(0x97B343);
    case M_DIRT:
        return hex(0xB87A52);
    case M_SAND:
        return hex(0xF4D795);
    case M_CLAY:
        return hex(0xC97C5E);
    case M_GRAVEL:
        return hex(0xA9A093);
    case M_STONE:
        return hex(0xA8969C);
    case M_SNOW:
        return hex(0xF6FAFF);
    case M_COAL:
        return hex(0x4A4A50);
    case M_COPPER:
        return hex(0x55C39A);
    case M_TIN:
        return hex(0xD2D2E6);
    case M_IRON:
        return hex(0xD9743C);
    case M_GOLD:
        return hex(0xFFCB3A);
    case M_SULFUR:
        return hex(0xF4E94E);
    case M_SALTPETER:
        return hex(0xF2ECDC);
    case M_BASALT:
        return hex(0x6E6A70);
    case M_LIMESTONE:
        return hex(0xDDD3B8);
    case M_ICE:
        return hex(0xBFE8F8);
    case M_TILLED:
        return hex(0x94604A);
    case M_MUD:
        return hex(0x86693C);
    case M_BEDROCK:
        return hex(0x4A474C);
    case M_PACKED:
        return hex(0xC98F62);
    case M_CRYSTAL:
        return hex(0xB48CF0);
    case M_LOOSE:
        return hex(0xB87A52);
    default:
        return hex(0x808080);
    }
}

float material_hardness(Mat m) {
    switch (m) {
    case M_SAND:
    case M_SNOW:
    case M_TILLED:
    case M_MUD:
    case M_LOOSE:
        return 0.05F;
    case M_TURF:
    case M_DIRT:
        return 0.10F;
    case M_CLAY:
    case M_GRAVEL:
    case M_PACKED:
        return 0.18F;
    case M_ICE:
    case M_COAL:
    case M_SULFUR:
    case M_SALTPETER:
        return 0.40F;
    case M_LIMESTONE:
        return 0.45F;
    case M_STONE:
    case M_COPPER:
    case M_TIN:
        return 0.50F;
    case M_BASALT:
    case M_IRON:
    case M_CRYSTAL:
        return 0.65F;
    case M_GOLD:
        return 0.60F;
    case M_BEDROCK:
        return 9.0F;
    default:
        return 0;
    }
}

float material_span(Mat m) {
    switch (m) {
    case M_SAND:
    case M_SNOW:
    case M_TILLED:
    case M_MUD:
    case M_LOOSE:
        return 1.2F;
    case M_GRAVEL:
        return 1.8F;
    case M_TURF:
    case M_DIRT:
        return 2.6F;
    case M_CLAY:
    case M_PACKED:
        return 3.4F;
    case M_COAL:
    case M_SULFUR:
    case M_SALTPETER:
    case M_ICE:
        return 5.0F;
    default:
        return 7.5F;
    }
}

Generator::Generator(std::uint32_t seed, int version) : seed_(seed), version_(version) {
    if (version_ > 2) {
        // Одна из рек проходит недалеко от начала мира.
        angle_ = 6.28318F * hash01(3, 5, 7, seed_ + 80);
        ca_ = std::cos(angle_);
        sa_ = std::sin(angle_);
        shift_a_ = 150.0F - stream(0, 0, 0);
        shift_b_ = 900.0F - stream(0, 0, 1);
    }
}

/// Реки третьего поколения - извилистые линии без концов: каждая пересекает сушу от моря до моря.
/// Возвращает координату поперёк русел.
float Generator::stream(float x, float z, int family) const {
    const float a = x * ca_ + z * sa_, b = z * ca_ - x * sa_;
    const float u = family == 0 ? a : b, v = family == 0 ? b : a;
    const auto s = seed_ + 81U + static_cast<std::uint32_t>(family) * 3U;
    return u + 520 * fbm2(v / 1500, u / 2800, 2, s) + 46 * noise2(v / 230, u / 460, s + 2);
}

/// Расстояние до ближайшего русла и его полуширина, м.
float Generator::river_at(float x, float z, float& half) const {
    float best = 1e9F;
    half = 12;
    for (int f = 0; f < 2; ++f) {
        const float w = f == 0 ? 1700.0F : 2500.0F;
        const float s = stream(x, z, f) + (f == 0 ? shift_a_ : shift_b_);
        const float n = std::round(s / w);
        float d = std::fabs(s - n * w);
        if (d < 260) {
            // Поперечная координата растянута на изгибах: приводим к настоящим метрам.
            const float e = 6;
            const float gx = (stream(x + e, z, f) - stream(x - e, z, f)) / (2 * e),
                        gz = (stream(x, z + e, f) - stream(x, z - e, f)) / (2 * e);
            d /= std::max(0.6F, std::sqrt(gx * gx + gz * gz));
        }
        // У шестой версии русло шире на пологие берега: стрежень остаётся прежним, суда проходят.
        const float hw = (f == 0 ? 11.0F : 8.5F) + (version_ > 5 ? 3.5F : 0.0F) +
                         6.0F * noise2(x / 420, z / 420, seed_ + 88);
        if (d - hw < best - half) {
            best = d;
            half = hw;
        }
    }
    return best;
}

/// Суша и море третьего поколения: материки на несколько километров, между ними океаны, проливы,
/// острова всех размеров и отмели.
float Generator::land(float x, float z, float wx, float wz) const {
    const float r = std::sqrt(x * x + z * z);
    float c =
        2.6F * fbm2(wx / 7600, wz / 7600, 5, seed_ + 3) - 0.14F + 0.75F * smooth(1700, 250, r);
    // Архипелаги: крупные острова и мелкая россыпь, местами густо, местами пусто.
    const float many = smooth(-0.15F, 0.40F, fbm2(x / 4100, z / 4100, 2, seed_ + 90));
    const float big = fbm2(wx / 1250, wz / 1250, 3, seed_ + 91),
                small = fbm2(wx / 330, wz / 330, 3, seed_ + 92);
    const float isle =
        std::max((big - 0.40F + 0.16F * many) * 1.5F, (small - 0.52F + 0.22F * many) * 0.8F);
    c = std::max(c, std::min(isle, 0.30F));
    // Проливы режут материки поперёк.
    const float cut = std::fabs(fbm2(wx / 4300 + 31, wz / 4300, 2, seed_ + 93));
    if (c > -0.30F)
        c = lerp(c, -0.30F, smooth(0.030F, 0.010F, cut) * smooth(1200, 2200, r));
    // Берег не по линейке: бухточки, мыски и мелкая рябь кромки.
    const float near = smooth(0.14F, 0.02F, std::fabs(c));
    if (near > 0)
        c += near * (0.024F * noise2(x / 135, z / 135, seed_ + 96) +
                     0.012F * noise2(x / 41, z / 41, seed_ + 97) +
                     0.0045F * noise2(x / 14, z / 14, seed_ + 98));
    return c;
}

Column Generator::column(float x, float z) const {
    Column c;
    const bool wide = version_ > 2;
    const float wx = x + 60 * noise2(x / 310, z / 310, seed_ + 1),
                wz = z + 60 * noise2(x / 310, z / 310, seed_ + 2);
    // Материк: у начала мира всегда суша.
    const float home = 0.30F * smooth(900, 150, std::sqrt(x * x + z * z));
    const float cont =
        wide ? land(x, z, wx, wz) : fbm2(wx / 1500, wz / 1500, 4, seed_ + 3) + 0.10F + home;
    float h;
    if (cont < -0.12F)
        h = lerp(-38, -10, smooth(-0.60F, -0.12F, cont));
    else if (cont < 0.0F)
        h = lerp(-10, -1.6F, smooth(-0.12F, 0.0F, cont));
    else if (wide && cont < 0.11F) {
        // Морской пляж: от воды песок поднимается полого, местами шире, местами уже.
        const float back = 0.066F + 0.024F * noise2(x / 420, z / 420, seed_ + 99);
        h = cont < 0.016F ? lerp(-1.6F, 0.12F, cont / 0.016F)
            : cont < back ? lerp(0.12F, 1.35F, (cont - 0.016F) / (back - 0.016F))
                          : lerp(1.35F, 3.3F, smooth(back, 0.11F, cont));
    } else if (cont < 0.05F)
        h = lerp(-1.6F, 3.0F, smooth(0.0F, 0.05F, cont));
    else
        h = wide ? 3.3F + 8.7F * smooth(version_ > 4 ? 0.16F : 0.11F, 0.55F, cont)
                 : 3.0F + 9.0F * smooth(0.05F, 0.55F, cont);
    if (wide && cont < -0.05F) {
        // Отмели: песчаные банки посреди моря, судну с глубоким килем там не пройти.
        const float bank = smooth(0.46F, 0.62F, noise2(wx / 480, wz / 480, seed_ + 94));
        h = lerp(h, -2.0F - 1.2F * noise2(x / 60, z / 60, seed_ + 95), bank);
    }
    // С пятой версии холмы отступают от моря: между пляжем и ними - прибрежная равнина, по которой
    // можно идти вдоль воды и ставить порт.
    const bool plain = version_ > 4;
    const float land = plain  ? smooth(0.11F, 0.26F, cont)
                       : wide ? smooth(0.075F, 0.16F, cont)
                              : smooth(0.0F, 0.08F, cont);
    // Климат.
    c.temp = std::clamp(1.5F * fbm2(x / 1300 + 40, z / 1300, 3, seed_ + 5) + 0.05F, -1.0F, 1.0F);
    c.moist = std::clamp(1.5F * fbm2(x / 1100, z / 1100 + 70, 3, seed_ + 6), -1.0F, 1.0F);
    const float calm = smooth(700, 120, std::sqrt(x * x + z * z)); // родные места - мягкий климат
    c.temp = lerp(c.temp, 0.05F, calm * 0.85F);
    c.moist = lerp(c.moist, 0.15F, calm * 0.85F);
    // Равнины ровные, холмы большие и пологие.
    const float hilly = smooth(0.0F, 0.38F, fbm2(x / 620, z / 620, 2, seed_ + 7));
    const float roll = 0.5F + 0.5F * fbm2(wx / 170, wz / 170, 2, seed_ + 8);
    h += land *
         (hilly * (plain ? 31.0F : 26.0F) * roll * roll + 0.5F * noise2(x / 34, z / 34, seed_ + 9));
    // Горы.
    const float mm =
        smooth(0.12F, 0.42F, fbm2(x / 1700 - 20, z / 1700, 3, seed_ + 10) - 0.25F * calm) *
        (plain ? smooth(0.14F, 0.29F, cont) : smooth(0.04F, 0.2F, cont));
    if (mm > 0) {
        const float r1 = 1 - std::fabs(fbm2(wx / 430, wz / 430, 3, seed_ + 11)) * 2.0F;
        const float r2 = 1 - std::fabs(noise2(wx / 90, wz / 90, seed_ + 12));
        const float ridge = std::max(0.0F, r1);
        h += mm * (14 + 118 * ridge * ridge + 13 * r2 * ridge);
        c.rock = mm * smooth(0.15F, 0.6F, ridge);
    }
    // Пустынные дюны и ровные болота.
    const float dry =
        smooth(0.18F, 0.42F, c.temp) * smooth(0.05F, -0.22F, c.moist) * land * (1 - c.rock);
    if (dry > 0)
        h += dry * 5.5F * std::pow(std::max(0.0F, 1 - std::fabs(noise2(wx / 58, wz / 130, seed_ + 13))), 2.2F);
    const float bog = smooth(0.30F, 0.48F, c.moist) * smooth(0.5F, 0.2F, std::fabs(c.temp)) * land *
                      (1 - hilly) * (1 - c.rock);
    if (bog > 0)
        h = lerp(h, 0.55F + 0.9F * noise2(x / 13, z / 13, seed_ + 14), bog * 0.9F);
    // Реки прорезают сушу до уровня моря, поэтому по ним можно доплыть до океана.
    const bool soft = version_ > 1;
    if (wide) {
        if (cont > -0.06F) {
            float half = 0;
            const float d = river_at(x, z, half);
            // Долина у пятой версии шире, а её склон положе: у воды просторно.
            const float valley =
                plain ? smooth(half + 150, half + 28, d) : smooth(half + 105, half + 8, d);
            const float low = std::min(h, 1.2F + 0.06F * h);
            h = lerp(h, low, valley * (1 - 0.35F * mm));
            if (version_ > 3) {
                // Берег сходит к воде полого: песчаная полоса, за ней мягкий подъём к лугу.
                const float s = d - half,
                            wide_sand = 6.0F + 3.0F * noise2(x / 90, z / 90, seed_ + 89);
                const float slope = std::min(7.0F, half * 0.65F);
                c.river = smooth(4, version_ > 5 ? -slope - 2 : -slope, s);
                if (s < wide_sand + 16) {
                    const float bed = -3.0F - 1.9F * smooth(half - 3, half * 0.3F, d) -
                                      0.7F * noise2(x / 20, z / 20, seed_ + 16);
                    float under = lerp(bed, -0.45F, smooth(-slope, 0, s));
                    if (version_ > 5 && s < 0) {
                        // Дно уходит из-под ног постепенно: сперва отмель, где можно стоять, потом
                        // ровный склон. Круче - только в узких местах, иначе там не пройти судну.
                        const float u = -s, shelf = 4.0F,
                                    steep =
                                        std::clamp(2.5F / std::max(half - 6.0F, 1.0F), 0.33F, 0.9F);
                        const float d0 =
                            0.45F + 0.15F * std::min(u, shelf) + steep * std::max(0.0F, u - shelf);
                        under = -std::min(d0, -bed);
                    }
                    const float shore = s < 0 ? under : lerp(-0.45F, 1.05F, clamp01(s / wide_sand));
                    h = std::min(h, lerp(shore, h, smooth(wide_sand, wide_sand + 16, s)));
                }
            } else {
                c.river = smooth(half + 5, half - 4, d);
                const float bed = -3.0F - 1.9F * smooth(half, half * 0.35F, d) -
                                  0.7F * noise2(x / 20, z / 20, seed_ + 16);
                h = lerp(h, std::min(h, bed), c.river);
            }
        }
    } else if (cont > -0.02F) {
        const float rn = std::fabs(fbm2(wx / 760, wz / 760, 3, seed_ + 15));
        const float valley = soft ? smooth(0.19F, 0.045F, rn) : smooth(0.17F, 0.035F, rn);
        const float low = std::min(h, 1.2F + 0.06F * h);
        h = lerp(h, low, valley * (1 - 0.55F * mm));
        c.river = soft ? smooth(0.046F, 0.012F, rn) : smooth(0.034F, 0.014F, rn);
        h = lerp(h, std::min(h, -2.6F - 1.2F * noise2(x / 20, z / 20, seed_ + 16)), c.river);
    }
    // Озёра в низинах.
    const float lk = fbm2(x / 260, z / 260, 2, seed_ + 17);
    if (plain && cont > 0.06F && lk < -0.33F) // к озеру земля тоже спускается заранее
        h = lerp(h, std::min(h, 1.2F + 0.06F * h),
                 smooth(-0.33F, -0.45F, lk) * (1 - 0.6F * mm) * (1 - dry));
    if (cont > 0.06F && lk < -0.46F)
        h = lerp(h, -4.5F, smooth(-0.46F, -0.60F, lk) * (1 - mm) * (1 - dry));
    // У самой воды склон положе: получается пляж, по которому можно сойти.
    // В тёплых краях он почти плоский - кромка воды видна издалека.
    if (soft && h > -2.2F && h < 3.4F) {
        const float warm = h > 0 ? smooth(0.10F, 0.30F, c.temp) : 0.0F;
        const float low = lerp(0.42F, 0.24F, warm), end = lerp(2.2F, 3.4F, warm);
        h *= low + (1 - low) * smooth(0.0F, end, std::fabs(h));
    }
    // Вулканы: один шанс на большую клетку.
    const float cell = 2600;
    const auto gx = static_cast<std::int32_t>(std::floor(x / cell)),
               gz = static_cast<std::int32_t>(std::floor(z / cell));
    if (hash01(gx, gz, 1, seed_ + 18) < 0.45F) {
        const float vx = (static_cast<float>(gx) + 0.25F + 0.5F * hash01(gx, gz, 2, seed_ + 18)) *
                         cell,
                    vz = (static_cast<float>(gz) + 0.25F + 0.5F * hash01(gx, gz, 3, seed_ + 18)) *
                         cell;
        const float d = std::sqrt((x - vx) * (x - vx) + (z - vz) * (z - vz));
        float vh = 0;
        // Вулкан не вырастает поперёк реки.
        if (vx * vx + vz * vz > 640000 && d < 230 && (!wide || river_at(vx, vz, vh) - vh > 245)) {
            const float n = 10 * noise2(x / 26, z / 26, seed_ + 19);
            const float cone = 92 * std::pow(clamp01(1 - (d + n) / 230), 1.35F);
            const float base = std::max(h, 1.0F);
            h = d + n < 34
                    ? base + 92 * std::pow(1 - 34.0F / 230, 1.35F) - 26 * smooth(34, 16, d + n)
                    : base + cone;
            c.rock = std::max(c.rock, smooth(230, 170, d));
            if (d < 40)
                c.lava = base + 92 * std::pow(1 - 34.0F / 230, 1.35F) - 13;
            c.temp = lerp(c.temp, 0.6F, smooth(230, 90, d));
        }
    }
    c.height = h;
    // Море - то, что ниже берега материка. Река и озеро врезаны в сушу: у них материк под водой
    // есть.
    c.salt = cont < (wide ? 0.016F : 0.020F);
    const float t = c.temp - std::max(0.0F, h - 30) * 0.013F;
    if (h < -0.4F)
        c.biome = c.river > 0.3F || cont > 0.05F ? (t < -0.42F ? B_TUNDRA : B_OCEAN) : B_OCEAN;
    else if (h < 1.7F && cont < 0.07F)
        c.biome = B_BEACH;
    else if (c.rock > 0.55F || h > 62)
        c.biome = t < -0.42F ? B_TUNDRA : B_MOUNTAIN;
    else if (t < -0.42F)
        c.biome = B_TUNDRA;
    else if (bog > 0.5F)
        c.biome = B_SWAMP;
    else if (dry > 0.5F)
        c.biome = B_DESERT;
    else if (t < -0.16F)
        c.biome = B_TAIGA;
    else if (t > 0.26F)
        c.biome = c.moist > 0.10F ? B_JUNGLE : B_SAVANNA;
    else
        c.biome = c.moist > (wide ? -0.10F : 0.06F) ? B_FOREST : B_MEADOW;
    c.temp = t;
    c.table = std::max(0.0F, h * 0.55F - 3.0F - (c.biome == B_DESERT ? 7.0F : 0.0F));
    if (h - c.table < 3.5F)
        c.table = std::max(0.0F, h - 3.5F);
    return c;
}

/// Где пещеры выходят на поверхность: 1 - выходят, 0 - глубоко внизу.
float Generator::gate(float x, float z) const {
    return smooth(0.18F, 0.42F, noise2(x / 75, z / 75, seed_ + 30));
}

bool Generator::shallow(float x, float z, float depth) const {
    return lerp(7.0F, -3.0F, gate(x, z)) <= depth;
}

bool Generator::mouth(float x, float z, const Column& c, float step) const {
    return c.height >= 4 && c.rock < 0.2F && cave(x, std::floor(c.height / step) * step, z, c) <= 0;
}

bool Generator::mouths(float x, float z, float size) const {
    // Своды начинаются у самой травы, только если ворота открыты на семь десятых; меняются они за
    // десятки метров.
    for (int i = 0; i < 9; ++i)
        if (gate(x + size * 0.5F * static_cast<float>(i % 3),
                 z + size * 0.5F * static_cast<float>(i / 3)) > 0.45F)
            return true;
    return false;
}

float Generator::cave(float x, float y, float z, const Column& c) const {
    return Shaft(*this, x, z, c).cave(y);
}

float Generator::density(float x, float y, float z, const Column& c) const {
    return Shaft(*this, x, z, c).density(y);
}

Generator::Shaft::Shaft(const Generator& g, float x, float z, const Column& c)
    : height_(c.height), rock_(c.rock),
      // Вход на поверхность только местами и никогда под водой.
      roof_(lerp(7.0F, -3.0F, g.gate(x, z))), crumbly_(g.version_ > 6),
      floor_(WORLD_BOTTOM + 3 + 2 * noise2(x / 15, z / 15, g.seed_ + 35)),
      rough_(x / 9, z / 9, g.seed_ + 34), tube_(x / 34, z / 34, g.seed_ + 31),
      bend_(x / 37 + 9, z / 37, g.seed_ + 32), hall_(x / 58, z / 58, g.seed_ + 33) {}

float Generator::Shaft::cave(float y) {
    const float depth = height_ - y;
    const float s = hollow(y);
    // Корка тоньше метра над сводом не держится: она осыпалась ещё при рождении мира, и край у
    // входа толстый. Спрашиваем один раз на столбик и только там, где своды подходят к самой траве.
    if (crumbly_ && depth < CRUST && roof_ < CRUST) {
        if (std::isnan(under_))
            under_ = hollow(height_ - CRUST);
        return std::min(s, under_);
    }
    return s;
}

float Generator::Shaft::hollow(float y) {
    const float depth = height_ - y;
    if (depth < roof_ || (height_ < 4.0F && depth < 12))
        return 100;
    const float n1 = tube_.at(y / 24);
    if (std::fabs(n1) > 0.34F && depth < 18)
        return 100;
    const float n2 = bend_.at(y / 27);
    float s = (std::sqrt(n1 * n1 + n2 * n2) - 0.105F) * 26;
    if (depth > 16) {
        const float hall = hall_.at(y / 30);
        s = std::min(s, (0.50F - hall) * 26);
    }
    return s;
}

float Generator::Shaft::density(float y) {
    float d = (height_ - y) * (rock_ > 0.3F ? 0.72F : 0.92F);
    if (rock_ > 0.2F && std::fabs(d) < 9)
        d += rock_ * 2.4F * rough_.at(y / 7);
    if (d > -2)
        d = std::min(d, cave(y));
    return std::max(d, floor_ - y);
}

Mat Generator::material(float x, float y, float z, const Column& c) const {
    const float depth = c.height - y;
    if (y < WORLD_BOTTOM + 2)
        return M_BEDROCK;
    const float soil = c.rock > 0.35F ? 0.0F : 2.6F + 1.4F * noise2(x / 27, z / 27, seed_ + 40);
    if (depth < soil) {
        if (c.biome == B_DESERT || c.biome == B_BEACH)
            return M_SAND;
        if (c.biome == B_OCEAN)
            return noise2(x / 21, z / 21, seed_ + 41) > 0.25F ? M_CLAY
                                                              : (c.height < -9 ? M_GRAVEL : M_SAND);
        if (version_ > 1 && c.biome != B_TUNDRA && beach(x, z, c) > 0.5F)
            return M_SAND;
        if (depth < 0.55F)
            return c.biome == B_TUNDRA                     ? M_SNOW
                   : c.biome == B_SWAMP && c.height < 0.7F ? M_MUD
                                                           : M_TURF;
        const float n = noise3(x / 13, y / 6, z / 13, seed_ + 42);
        const bool wet = c.height < 6;
        if (n > (wet ? 0.18F : 0.48F))
            return M_CLAY;
        if (n < -0.52F)
            return M_GRAVEL;
        return M_DIRT;
    }
    if (c.rock > 0.35F && depth < 1.2F && c.temp < -0.42F)
        return M_SNOW;
    if (y < LAVA_LEVEL + 7 || c.lava > -900) {
        const float n = noise3(x / 11, y / 11, z / 11, seed_ + 43);
        if (n > 0.52F)
            return M_SULFUR;
        if (n < -0.60F)
            return M_CRYSTAL;
        return M_BASALT;
    }
    // Жилы: каждая руда на своей глубине.
    const float v = noise3(x / 7.5F, y / 5.5F, z / 7.5F, seed_ + 44);
    if (v > 0.50F) {
        const float w = noise3(x / 41, y / 23, z / 41, seed_ + 45);
        if (w < -0.30F)
            return M_COAL;
        if (w < -0.05F)
            return M_COPPER;
        if (w < 0.10F)
            return M_TIN;
        if (w < 0.36F)
            return depth > 7 || c.rock > 0.5F ? M_IRON : M_COAL;
        return depth > 22 ? M_GOLD : M_COAL;
    }
    if (v < -0.62F)
        return noise3(x / 33, y / 20, z / 33, seed_ + 46) > 0.05F ? M_SALTPETER : M_SULFUR;
    return noise3(x / 47, y / 13, z / 47, seed_ + 47) > 0.30F ? M_LIMESTONE : M_STONE;
}

/// Кромка песка без клочков: островок травы или проплешина меньше пары шагов сливается с тем, что
/// вокруг. У такого клочка поле едва переваливает за середину, поэтому соседей спрашиваем только в
/// узкой полосе у самой кромки.
float Generator::beach(float x, float z, const Column& c) const {
    const float b = shore(x, z, c);
    if (std::fabs(b - 0.5F) > 0.035F)
        return b;
    int sand = 0;
    for (int i = 0; i < 4; ++i) {
        const float px = x + (i == 0   ? 1.6F
                              : i == 1 ? -1.6F
                                       : 0.0F),
                    pz = z + (i == 2   ? 1.6F
                              : i == 3 ? -1.6F
                                       : 0.0F);
        sand += shore(px, pz, column(px, pz)) > 0.5F ? 1 : 0;
    }
    return sand == 4 ? std::max(b, 0.535F) : sand == 0 ? std::min(b, 0.465F) : b;
}

float Generator::shore(float x, float z, const Column& c) const {
    if (c.biome == B_SWAMP || c.biome == B_TUNDRA)
        return 0;
    const float a = noise2(x / 7.5F, z / 7.5F, seed_ + 50);
    if (version_ < 2)
        return smooth(1.35F, 0.65F, c.height + 0.4F * a);
    // В тёплых краях пляж шире: песок поднимается выше над водой.
    const float warm = smooth(0.12F, 0.34F, c.temp);
    return clamp01(0.5F + (0.74F + 1.05F * warm - c.height - (0.24F + 0.24F * warm) * a) * 0.55F);
}

float Generator::cliff(const Column& c, float slope) {
    return std::max(smooth(0.22F, 0.56F, slope), c.rock * smooth(0.06F, 0.32F, slope));
}

Rgb Generator::rock_color(float x, float z, const Column& c) const {
    if (c.lava > -900 || (c.rock > 0.5F && c.temp > 0.5F))
        return hex(0x7C7078);
    return mix(hex(0xBCA8A8), hex(0xA08E9A),
               smooth(-0.3F, 0.3F, noise2(x / 23, z / 23, seed_ + 52)));
}

Rgb Generator::grass_color(float x, float z, const Column& c) const {
    const float a = noise2(x / 7.5F, z / 7.5F, seed_ + 50), b = noise2(x / 31, z / 31, seed_ + 51);
    Rgb g = mix(hex(0x97B343), hex(0xABC04C), 0.8F * smooth(0.0F, 0.55F, b + 0.2F * a));
    g = mix(g, hex(0x82A548), 0.8F * smooth(0.0F, 0.55F, -b + 0.2F * a));
    const float hot = smooth(0.12F, 0.34F, c.temp), wet = smooth(-0.05F, 0.22F, c.moist),
                cold = smooth(-0.08F, -0.30F, c.temp);
    g = mix(g,
            mix(mix(hex(0xD6BC58), hex(0xE4CE70), smooth(-0.3F, 0.4F, a)),
                mix(hex(0x64A04C), hex(0x84B050), smooth(-0.3F, 0.4F, a)), wet),
            hot);
    g = mix(g, mix(hex(0x72A858), hex(0x8CB462), smooth(-0.3F, 0.4F, a)), cold);
    if (c.biome == B_SWAMP)
        g = mix(g, hex(0x7F9C3E), 0.7F);
    const float dry = smooth(0.18F, 0.42F, c.temp) * smooth(0.05F, -0.22F, c.moist);
    g = mix(g, mix(hex(0xF0CC8C), hex(0xF9E0A4), smooth(-0.4F, 0.4F, a)), smooth(0.25F, 0.6F, dry));
    g = mix(g, mix(hex(0xEEF4FB), hex(0xFFFFFF), smooth(-0.3F, 0.3F, a)),
            smooth(-0.36F, -0.46F, c.temp));
    return g;
}

Rgb Generator::ground_color(float x, float z, const Column& c, float slope) const {
    Rgb g = mix(grass_color(x, z, c), hex(0xF4D795), smooth(0.35F, 0.65F, beach(x, z, c)));
    g = mix(g, hex(0xB9BE8E), smooth(-1.0F, -7.0F, c.height) * 0.8F);
    return mix(g, rock_color(x, z, c), cliff(c, slope));
}

/// Виды природы. Номера совпадают с таблицей FLORA в game/src/world/flora_defs.gd.
enum Kind : std::int32_t {
    K_OAK,
    K_BIRCH,
    K_FIR,
    K_PINE,
    K_PALM,
    K_JUNGLE,
    K_ACACIA,
    K_CACTUS,
    K_WILLOW,
    K_DEAD,
    K_APPLE,
    K_BUSH,
    K_BERRY,
    K_FERN,
    K_REED,
    K_ROCK,
    K_ROCK_BIG,
    K_FLINT,
    K_STICK,
    K_MUSHROOM,
    K_FLOWER,
    K_FLAX,
    K_WHEAT,
    K_CARROT,
    K_POTATO,
    K_CORN,
    K_PUMPKIN,
    K_COTTON,
    K_HERB,
    K_PEBBLE,
    K_AGAVE,
    K_BANANA,
    K_KELP,
    K_CORAL,
    K_SHELL,
    K_BAMBOO,
    K_STACK,
    K_SEAGRASS,
    K_REEF,
    K_STARFISH,
    K_PONDWEED,
    K_LILY
};

std::vector<Scatter> Generator::groves(std::int32_t cx, std::int32_t cz, float size) const {
    std::vector<Scatter> out;
    const int n = static_cast<int>(size / 25.6F);
    const float step = size / static_cast<float>(n);
    for (int j = 0; j < n; ++j)
        for (int i = 0; i < n; ++i) {
            const std::int32_t gx = cx * n + i, gz = cz * n + j;
            auto r = [&](int k) { return hash01(gx, gz, 200 + k, seed_ + 65); };
            const float x = (static_cast<float>(gx) + 0.15F + 0.7F * r(0)) * step;
            const float z = (static_cast<float>(gz) + 0.15F + 0.7F * r(1)) * step;
            const Column c = column(x, z);
            if (c.height < 0.8F || c.river > 0.2F || c.lava > -900)
                continue;
            const float grove = noise2(x / 38, z / 38, seed_ + 62);
            float p = 0;
            std::int32_t k = 0;
            switch (c.biome) {
            case B_FOREST:
                p = grove > -0.15F ? 0.95F : 0.40F;
                k = r(2) < 0.22F ? 1 : 0;
                break;
            case B_TAIGA:
                p = grove > -0.25F ? 0.95F : 0.40F;
                k = 1;
                break;
            case B_JUNGLE:
                p = 0.85F;
                k = 2;
                break;
            case B_MEADOW:
                p = version_ > 2 ? (grove > 0.0F ? 0.75F : 0.22F) : grove > 0.30F ? 0.60F : 0.05F;
                k = grove > (version_ > 2 ? 0.0F : 0.30F) ? 0 : 3;
                break;
            case B_SAVANNA:
            case B_SWAMP:
                p = 0.22F;
                k = 3;
                break;
            case B_TUNDRA:
                p = grove > 0.25F ? 0.35F : 0.0F;
                k = 1;
                break;
            case B_MOUNTAIN:
                p = c.height < 75 && std::fabs(height(x + 4, z) - c.height) < 3.0F ? 0.30F : 0.0F;
                k = 1;
                break;
            default:
                break;
            }
            if (r(3) < p)
                out.push_back({x, c.height, z, 0.85F + 0.4F * r(4), 6.28318F * r(5), r(6), k, 1U});
        }
    return out;
}

namespace {
/// Деревьям нужен простор: в клетке леса дерево может встать, только если ближе room метров нет
/// клетки постарше. Возвращает, во сколько раз поднять вероятность дерева в такой клетке, 0 - места
/// нет.
float roomy(std::int32_t gx, std::int32_t gz, float step, float room, std::uint32_t seed) {
    auto r = [&](std::int32_t a, std::int32_t b, int k) {
        return hash01(a, b, 100 + k, seed + 61);
    };
    auto at = [&](std::int32_t a, float v) {
        return (static_cast<float>(a) + 0.12F + 0.76F * v) * step;
    };
    const float x = at(gx, r(gx, gz, 0)), z = at(gz, r(gx, gz, 1));
    const std::uint32_t mine = hash3(gx, gz, 8, seed + 66);
    for (std::int32_t b = gz - 2; b <= gz + 2; ++b)
        for (std::int32_t a = gx - 2; a <= gx + 2; ++a) {
            if ((a == gx && b == gz) || hash3(a, b, 8, seed + 66) <= mine)
                continue;
            const float dx = at(a, r(a, b, 0)) - x, dz = at(b, r(a, b, 1)) - z;
            if (dx * dx + dz * dz < room * room)
                return 0;
        }
    const float full = 3.14159F * room * room / (step * step);
    return full / (1.0F - std::exp(-full));
}
} // namespace

float Generator::girth(std::int32_t kind) {
    return kind == K_ROCK ? 0.5F : kind == K_ROCK_BIG ? 1.5F : 0.0F;
}

std::vector<Scatter> Generator::scatter(std::int32_t cx, std::int32_t cz, float size) const {
    std::vector<Scatter> out;
    const float step = 2.6F;
    const int n = static_cast<int>(size / step);
    for (int j = 0; j < n; ++j)
        for (int i = 0; i < n; ++i) {
            const std::int32_t gx = cx * n + i, gz = cz * n + j;
            const std::uint32_t h = hash3(gx, gz, 7, seed_ + 60);
            auto r = [&](int k) { return hash01(gx, gz, 100 + k, seed_ + 61); };
            const float x =
                (static_cast<float>(cx) +
                 (static_cast<float>(i) + 0.12F + 0.76F * r(0)) / static_cast<float>(n)) *
                size;
            const float z =
                (static_cast<float>(cz) +
                 (static_cast<float>(j) + 0.12F + 0.76F * r(1)) / static_cast<float>(n)) *
                size;
            const Column c = column(x, z);
            const float slope = std::max(std::fabs(height(x + 1, z) - c.height),
                                         std::fabs(height(x, z + 1) - c.height));
            if (cave(x, c.height - 0.5F, z, c) < 1.5F)
                continue;
            const float p = r(2), q = r(3), grove = noise2(x / 38, z / 38, seed_ + 62);
            std::int32_t k = -1;
            float s = 0.8F + 0.45F * r(4);
            const bool steep = slope > 0.75F;
            // Доля деревьев: all - сколько их здесь всего, room - на каком расстоянии кроны не
            // мешают друг другу.
            float gain = -1;
            auto tree = [&](float w, float all, float room) {
                if (version_ < 5)
                    return w;
                if (gain < 0)
                    gain = roomy(gx, gz, size / static_cast<float>(n), room, seed_);
                return w * std::min(gain, 0.95F / all);
            };
            auto pick = [&](std::initializer_list<std::pair<float, std::int32_t>> list) {
                float acc = 0;
                for (auto [w, kind] : list) {
                    acc += w;
                    if (p < acc) {
                        k = kind;
                        return;
                    }
                }
            };
            if (version_ > 1 && c.height < -0.7F && c.height > -4.0F && c.river < 0.05F &&
                grove > 0.12F && q < 0.016F) {
                // Скалы, что торчат из моря у берега.
                k = K_STACK;
            } else if (c.height < -0.5F) {
                // Дно живёт островками: где-то заросли, где-то риф, между ними чистый песок.
                const float deep = -c.height, patch = noise2(x / 13, z / 13, seed_ + 63);
                const bool fresh = c.river > 0.05F, warm = c.temp > 0.10F && !fresh;
                const float weed = smooth(-0.05F, 0.30F, patch),
                            reef = warm ? smooth(0.0F, -0.30F, patch) : 0.0F;
                // В реке дно заросшее почти сплошь, у поверхности в тихих местах - кувшинки.
                const bool calm =
                    fresh && deep < 3.2F && noise2(x / 19, z / 19, seed_ + 64) > 0.18F;
                if (deep < 26)
                    pick({{calm ? 0.20F : 0.0F, K_LILY},
                          {fresh ? 0.26F + 0.26F * weed
                                 : 0.10F + 0.42F * weed * smooth(0.6F, 1.4F, deep),
                           K_SEAGRASS},
                          {fresh && deep > 1.3F ? 0.10F + 0.22F * weed : 0.0F, K_PONDWEED},
                          {deep > 2.0F && !fresh ? 0.05F + 0.28F * weed : 0.0F, K_KELP},
                          {deep > 1.2F ? 0.24F * reef : 0.0F, K_REEF},
                          {deep > 1.2F ? 0.20F * reef : 0.0F, K_CORAL},
                          {0.045F, K_ROCK},
                          {deep > 4.0F ? 0.012F : 0.0F, K_ROCK_BIG},
                          {0.06F, K_PEBBLE},
                          {fresh ? 0.0F : 0.035F, K_SHELL},
                          {fresh ? 0.0F : 0.030F, K_STARFISH}});
                if (k == K_KELP)
                    s *= std::clamp(deep / 3.2F, 0.75F, 2.1F);
                if (k == K_PONDWEED)
                    s *= std::clamp((deep - 0.25F) / 1.9F, 0.55F, 1.7F);
            } else if (version_ > 2 && (c.height < 0.5F || beach(x, z, c) > 0.5F)) {
                // Пляж: прибой наносит ракушки, гальку, кремень и палки. У самой воды густо, выше
                // реже.
                const bool fresh = c.river > 0.05F;
                const float wrack = smooth(1.0F, 0.15F, c.height), line = 0.7F + 0.6F * r(9);
                pick({{fresh && c.height < 0.5F ? 0.09F : 0.0F, K_REED},
                      {(fresh ? 0.03F : 0.045F + 0.13F * wrack) * line, K_SHELL},
                      {(0.045F + 0.10F * wrack) * line, K_PEBBLE},
                      {(0.020F + 0.035F * wrack) * line, K_FLINT},
                      {(0.035F + 0.065F * wrack) * line, K_STICK},
                      {c.temp > 0.15F && c.height > 0.7F ? tree(0.035F, 0.035F, 5.0F) : 0.0F,
                       K_PALM}});
            } else if (c.height < 0.5F ||
                       (version_ > 1 && c.biome != B_BEACH && beach(x, z, c) > 0.5F)) {
                pick({{c.biome == B_BEACH ? 0.0F
                       : version_ > 1     ? 0.07F
                                          : 0.22F,
                       K_REED},
                      {0.05F, K_SHELL},
                      {0.05F, K_FLINT},
                      {0.05F, K_PEBBLE}});
            } else
                switch (c.biome) {
                case B_BEACH:
                    pick({{c.temp > 0.15F ? tree(0.05F, 0.05F, 5.0F) : 0.0F, K_PALM},
                          {0.04F, K_SHELL},
                          {0.03F, K_PEBBLE},
                          {0.02F, K_STICK},
                          {0.02F, K_FLINT}});
                    break;
                case B_MEADOW: {
                    // На равнинах рощи и перелески, между ними поляны.
                    const float full = version_ > 2    ? (grove > 0.0F ? 0.13F : 0.022F)
                                       : grove > 0.30F ? 0.10F
                                                       : 0.006F;
                    const float t = tree(full, full * 1.02F, 4.3F);
                    pick({{t * 0.6F, K_OAK},
                          {t * 0.3F, K_BIRCH},
                          {t * 0.12F, K_APPLE},
                          {0.05F, K_FLOWER},
                          {0.012F, K_BUSH},
                          {0.012F, K_BERRY},
                          {0.016F, K_FLAX},
                          {0.012F, K_WHEAT},
                          {0.008F, K_CARROT},
                          {0.007F, K_POTATO},
                          {0.010F, K_ROCK},
                          {0.022F, K_PEBBLE},
                          {0.012F, K_FLINT},
                          {0.020F, K_STICK},
                          {0.010F, K_HERB}});
                    break;
                }
                case B_FOREST: {
                    const float full = grove > -0.15F ? 0.20F : 0.05F;
                    const float t = tree(full, full, 4.2F);
                    pick({{t * 0.45F, K_OAK},
                          {t * 0.25F, K_BIRCH},
                          {t * 0.25F, K_FIR},
                          {t * 0.05F, K_APPLE},
                          {0.05F, K_FERN},
                          {0.03F, K_BUSH},
                          {0.015F, K_BERRY},
                          {0.022F, K_MUSHROOM},
                          {0.045F, K_STICK},
                          {0.020F, K_PEBBLE},
                          {0.010F, K_FLINT},
                          {0.012F, K_ROCK},
                          {0.010F, K_HERB},
                          {0.010F, K_FLOWER},
                          {0.006F, K_CARROT}});
                    break;
                }
                case B_TAIGA: {
                    const float full = grove > -0.25F ? 0.22F : 0.06F;
                    const float t = tree(full, full, 3.5F);
                    pick({{t * 0.65F, K_FIR},
                          {t * 0.30F, K_PINE},
                          {t * 0.05F, K_BIRCH},
                          {0.03F, K_FERN},
                          {0.018F, K_BERRY},
                          {0.020F, K_MUSHROOM},
                          {0.040F, K_STICK},
                          {0.020F, K_PEBBLE},
                          {0.018F, K_ROCK},
                          {0.010F, K_FLINT}});
                    break;
                }
                case B_TUNDRA:
                    pick({{tree(grove > 0.25F ? 0.05F : 0.006F, 0.054F, 3.5F), K_FIR},
                          {0.004F, K_DEAD},
                          {0.016F, K_ROCK},
                          {0.012F, K_PEBBLE},
                          {0.008F, K_FLINT},
                          {0.008F, K_STICK}});
                    break;
                case B_DESERT:
                    pick({{0.022F, K_CACTUS},
                          {0.010F, K_AGAVE},
                          {0.006F, K_DEAD},
                          {0.014F, K_ROCK},
                          {0.012F, K_PEBBLE},
                          {0.008F, K_FLINT},
                          {0.006F, K_STICK},
                          {c.height < 3 ? tree(0.08F, 0.08F, 5.0F) : 0.0F, K_PALM}});
                    break;
                case B_SAVANNA:
                    pick({{tree(0.020F, 0.020F, 5.2F), K_ACACIA},
                          {0.012F, K_BUSH},
                          {0.010F, K_COTTON},
                          {0.010F, K_CORN},
                          {0.010F, K_ROCK},
                          {0.016F, K_PEBBLE},
                          {0.016F, K_STICK},
                          {0.008F, K_FLINT},
                          {0.006F, K_PUMPKIN},
                          {0.006F, K_HERB}});
                    break;
                case B_JUNGLE:
                    pick({{tree(0.13F, 0.18F, 4.6F), K_JUNGLE},
                          {tree(0.05F, 0.18F, 4.6F), K_PALM},
                          {0.05F, K_BAMBOO},
                          {0.03F, K_BANANA},
                          {0.10F, K_FERN},
                          {0.03F, K_BUSH},
                          {0.012F, K_COTTON},
                          {0.012F, K_CORN},
                          {0.03F, K_STICK},
                          {0.014F, K_PEBBLE},
                          {0.008F, K_FLINT},
                          {0.008F, K_HERB}});
                    break;
                case B_MOUNTAIN:
                    pick({{steep || c.height > 75 ? 0.0F : tree(0.05F, 0.05F, 3.6F), K_PINE},
                          {0.03F, K_ROCK},
                          {0.012F, K_ROCK_BIG},
                          {0.03F, K_PEBBLE},
                          {0.02F, K_FLINT},
                          {0.008F, K_HERB}});
                    break;
                case B_SWAMP:
                    pick({{tree(0.05F, 0.05F, 4.4F), K_WILLOW},
                          {0.008F, K_DEAD},
                          {0.10F, K_REED},
                          {0.03F, K_FERN},
                          {0.025F, K_MUSHROOM},
                          {0.03F, K_STICK},
                          {0.01F, K_HERB}});
                    break;
                default:
                    break;
                }
            if (k < 0)
                continue;
            if (steep && k <= K_APPLE && k != K_PINE)
                continue;
            if (slope > 1.4F)
                continue;
            if (k == K_ROCK || k == K_ROCK_BIG)
                s *= 0.6F + 0.9F * q;
            out.push_back({x, c.height, z, s, 6.28318F * r(5), r(6), k, h | 1U});
            if (k == K_SEAGRASS || k == K_PONDWEED) {
                // Трава на дне растёт куртинами, а не по кустику.
                const int extra = 1 + static_cast<int>(r(7) * (c.river > 0.05F ? 2.99F : 1.99F));
                for (int e = 0; e < extra; ++e) {
                    const float a = 6.28318F * r(10 + e), d = 0.35F + 0.75F * r(14 + e);
                    const float ex = x + d * std::cos(a), ez = z + d * std::sin(a);
                    out.push_back({ex, height(ex, ez), ez, s * (0.55F + 0.45F * r(18 + e)),
                                   6.28318F * r(22 + e), r(26 + e),
                                   e == 1 ? static_cast<std::int32_t>(K_SEAGRASS) : k,
                                   hash3(gx, gz, 30 + e, seed_ + 60) | 1U});
                }
            }
            if (version_ > 1 && k == K_PALM) {
                // У подножия пальмы - кустики и камень.
                const int extra = 1 + static_cast<int>(r(7) * 2.99F);
                for (int e = 0; e < extra; ++e) {
                    const float a = 6.28318F * r(10 + e), d = 0.55F + 0.9F * r(14 + e);
                    const float ex = x + d * std::cos(a), ez = z + d * std::sin(a);
                    const float eh = height(ex, ez);
                    if (eh < 0.15F)
                        continue;
                    const bool rock = e == 2;
                    out.push_back({ex, eh, ez,
                                   rock ? 0.40F + 0.25F * r(18) : 0.8F + 0.6F * r(18 + e),
                                   6.28318F * r(22 + e), r(26 + e), rock ? K_ROCK : K_FERN,
                                   hash3(gx, gz, 30 + e, seed_ + 60) | 1U});
                }
            }
        }
    return out;
}

} // namespace builto
