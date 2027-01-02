#include "builto/song.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace builto {
namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr int kBands = 5;

/// Где у гласной горбы спектра, Гц, и насколько они громкие: по ним ухо и отличает «а» от «у».
struct Shape {
    std::array<double, kBands> hz;
    std::array<double, kBands> gain;
};

constexpr std::array<Shape, 6> kShapes = {{
    {{680, 1120, 2480, 3300, 3900}, {1.00, 0.55, 0.16, 0.12, 0.05}},  // а
    {{470, 820, 2400, 3250, 3800}, {1.00, 0.45, 0.10, 0.08, 0.03}},   // о
    {{330, 700, 2250, 3200, 3700}, {1.00, 0.30, 0.05, 0.04, 0.02}},   // у
    {{480, 1700, 2500, 3350, 3900}, {1.00, 0.35, 0.20, 0.12, 0.05}},  // э
    {{300, 2100, 2850, 3500, 4000}, {1.00, 0.22, 0.18, 0.12, 0.05}},  // и
    {{240, 950, 2100, 3000, 3600}, {1.00, 0.06, 0.03, 0.01, 0.00}},   // м
}};

class Noise {
public:
    explicit Noise(std::uint32_t seed) : state_(seed * 2654435761U + 1U) {}
    double next() {
        state_ ^= state_ << 13U;
        state_ ^= state_ >> 17U;
        state_ ^= state_ << 5U;
        return static_cast<double>(state_) / 2147483648.0 - 1.0;
    }

private:
    std::uint32_t state_;
};

/// Один горб: полосовой звон второго порядка.
struct Band {
    double a = 0.0, b = 0.0, g = 0.0, y1 = 0.0, y2 = 0.0;
    void tune(double hz, double wide, double rate) {
        const double r = std::exp(-kPi * wide / rate);
        a = 2.0 * r * std::cos(2.0 * kPi * hz / rate);
        b = -r * r;
        g = (1.0 - r) * std::sqrt(1.0 - 2.0 * r * std::cos(4.0 * kPi * hz / rate) + r * r);
    }
    double step(double x) {
        const double y = g * x + a * y1 + b * y2;
        y2 = y1;
        y1 = y;
        return y;
    }
};

double smooth(double x) {
    x = std::clamp(x, 0.0, 1.0);
    return x * x * (3.0 - 2.0 * x);
}

}  // namespace

std::vector<std::int16_t> sing(const std::vector<Note>& notes, const Singer& who, int rate) {
    double whole = 0.25;
    for (const Note& n : notes) {
        whole += std::max(0.02F, n.beat);
    }
    const auto total = static_cast<std::size_t>(whole * rate);
    std::vector<double> wave(total, 0.0);
    std::array<Band, kBands> bands;
    Shape now = kShapes[5];
    Noise dice(who.seed);
    double phase = 0.0;
    double pitch = 0.0;
    bool had = false;
    double level = 0.0;
    double drift = 0.0;
    double aim = 0.0;
    double tilt = 0.0;
    double air = 0.0;
    std::size_t i = 0;
    constexpr int kBlock = 32;  // настройку горбов меняем не на каждом отсчёте
    for (const Note& n : notes) {
        const auto len = static_cast<std::size_t>(std::max(0.02F, n.beat) * static_cast<float>(rate));
        const bool rest = std::isnan(n.pitch);
        const double from = had ? pitch : n.pitch - 1.2;  // первую ноту берут снизу, как поют люди
        const double off = dice.next() * 0.10;
        const Shape& to = kShapes[static_cast<std::size_t>(std::clamp(n.vowel, 0, 5))];
        const double sec = static_cast<double>(len) / rate;
        for (std::size_t k = 0; k < len && i < total; ++k, ++i) {
            const double t = static_cast<double>(k) / rate;
            if (k % kBlock == 0) {
                // Согласная: рот на миг прикрыт, звонкая при этом ещё гудит в нос.
                const double shut = n.start == 1 ? 1.0 - smooth(t / 0.07) : 0.0;
                for (std::size_t q = 0; q < kBands; ++q) {
                    const double hz = to.hz[q] + (kShapes[5].hz[q] - to.hz[q]) * shut * 0.7;
                    const double gain = to.gain[q] + (kShapes[5].gain[q] - to.gain[q]) * shut;
                    const double speed = 1.0 - std::exp(-static_cast<double>(kBlock) / (0.028 * rate));
                    now.hz[q] += (hz - now.hz[q]) * speed;
                    now.gain[q] += (gain - now.gain[q]) * speed;
                    bands[q].tune(std::min(now.hz[q] * who.size, rate * 0.45), 70.0 + 0.055 * now.hz[q], rate);
                }
                aim = dice.next();
                drift += (aim - drift) * 0.02;
            }
            double want = 0.0;
            if (!rest) {
                const double glide = smooth(t / (n.start == 4 ? 0.12 : 0.07));
                const double swing = who.shake * smooth((t - 0.28) / 0.35) * std::sin(2.0 * kPi * (5.1 + drift) * t);
                pitch = from + (n.pitch + off - from) * glide;
                const double hz = who.root * std::pow(2.0, (pitch + swing + drift * 0.9) / 12.0);
                phase += hz / rate;
                const double in = n.start == 4 ? 1.0 : smooth(t / (n.start == 3 ? 0.018 : 0.05));
                const double out = smooth((sec - t) / (sec > 0.5 ? 0.14 : 0.06));
                // К концу долгой ноты воздух кончается, и она тише.
                want = (0.35 + 0.65 * in) * (0.30 + 0.70 * out) * (1.0 - 0.22 * std::min(1.0, t / 1.6));
                if (n.start != 4) {
                    want *= 0.25 + 0.75 * in;
                }
                had = true;
            }
            level += (want - level) * (1.0 - std::exp(-1.0 / (0.012 * rate)));
            phase -= std::floor(phase);
            // Связки: смыкаются резко, раскрываются плавно. Чем тише, тем мягче.
            constexpr double kOpen = 0.62;
            double puls = 0.0;
            if (phase < kOpen) {
                const double u = phase / kOpen;
                puls = u * u * (3.0 - 4.0 * u);  // производная потока воздуха, в среднем ноль
            }
            const double grit = dice.next();
            tilt += (puls - tilt) * 0.55;
            air += (grit - air) * 0.35;
            double breath = air * (0.05 + 0.20 * who.rough) * (phase < kOpen ? 1.0 : 0.35);
            if (n.start == 2 && !rest) {
                breath += air * 1.3 * (1.0 - smooth(t / 0.09));
            }
            const double hit = n.start == 3 && !rest && t < 0.014 ? grit * 0.5 * (1.0 - t / 0.014) : 0.0;
            const double x = (tilt * (1.0 + who.rough * 0.25 * grit) + breath) * level + hit;
            double y = 0.0;
            for (std::size_t q = 0; q < kBands; ++q) {
                y += bands[q].step(x) * now.gain[q] * (q % 2 == 0 ? 1.0 : -1.0);
            }
            wave[i] = y;
        }
        if (rest) {
            had = false;
        }
    }
    double top = 1e-6;
    for (const double v : wave) {
        top = std::max(top, std::abs(v));
    }
    std::vector<std::int16_t> out(total);
    for (std::size_t k = 0; k < total; ++k) {
        // Пики мягко прижаты: голос ровнее, и его не приходится делать тише из-за одной ноты.
        const double v = std::tanh(wave[k] / top * 1.6) / std::tanh(1.6);
        out[k] = static_cast<std::int16_t>(std::lround(v * 27000.0));
    }
    return out;
}

}  // namespace builto
