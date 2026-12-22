#pragma once

#include "builto/commands/command.hpp"
#include "builto/terrain/solid_field.hpp"

namespace builto::tools {

/// Решает, какой удар лопатой имел в виду игрок: ткнул в землю под ногами - яма, в стену перед
/// собой - проход, в потолок или высоко на стену - выемка.
[[nodiscard]] commands::Dig plan_blow(const terrain::Hit& hit, Vec3d direction, Vec3d feet);

} // namespace builto::tools
