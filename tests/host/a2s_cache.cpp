// The AIR -> SPIR-V cache format (src/metal/air2spv/cache.h): a translation survives a round trip, and a file that is
// damaged, cut short or for another input reads as a miss. A host test, not run through Scion. Build and run:
//   (with Scion's patch applied to Indium, as scripts/fetch-deps.sh does)
//   g++ -std=c++17 -include cstdint -I $DEPS/indium/include -I src/metal/air2spv tests/host/a2s_cache.cpp -o /tmp/a2s && /tmp/a2s
#include "cache.h"
#include <cassert>
#include <cstdio>
using namespace Iridium;

int main() {
    const char input[] = "a metallib, as far as the cache cares: bytes";
    unsigned spv[3] = {0x07230203, 0x00010600, 7};
    OutputInfo info;
    FunctionInfo &f = info.functionInfos["vertex_main"];
    f.type = FunctionType::Vertex;
    f.bindings.push_back({BindingType::Buffer, 2, 5, TextureAccessType::Sample, 0});
    f.bindings.push_back({BindingType::Texture, 1, 9, TextureAccessType::ReadWrite, 3});
    EmbeddedSampler s{};
    s.widthAddressMode = EmbeddedSampler::AddressMode::Repeat;
    s.mipmapFilter = EmbeddedSampler::MipFilter::Linear;
    s.usesNormalizedCoordinates = true;
    s.compareFunction = EmbeddedSampler::CompareFunction::Less;
    s.anisotropyLevel = 8;
    s.lodMin = 0.5f; s.lodMax = 12.f;
    f.embeddedSamplers.push_back(s);
    f.functionConstants = {{"hasFog", 0}, {"lights", 3}};
    f.writesDepth = true;
    f.readsRenderTargets = true;
    f.argumentIds[2] = {{1, 0, 2, 4}, {-1, 16, 0, 1}};
    f.argumentSizes[2] = 64;
    info.functionInfos["kernel_x"].type = FunctionType::Kernel;

    std::string file = a2s_cache::encode(input, sizeof input, spv, sizeof spv, info);
    std::string got;
    OutputInfo back;
    assert(a2s_cache::decode(file, input, sizeof input, got, back));
    assert(got.size() == sizeof spv && !memcmp(got.data(), spv, sizeof spv));
    assert(back.functionInfos.size() == 2 && back.functionInfos["kernel_x"].type == FunctionType::Kernel);
    FunctionInfo &g = back.functionInfos["vertex_main"];
    assert(g.type == FunctionType::Vertex && g.bindings.size() == 2 && g.embeddedSamplers.size() == 1);
    assert(g.bindings[1].type == BindingType::Texture && g.bindings[1].internalIndex == 9 &&
           g.bindings[1].textureAccessType == TextureAccessType::ReadWrite && g.bindings[1].embeddedSamplerIndex == 3);
    assert(g.functionConstants.size() == 2 && g.functionConstants[1].first == "lights" && g.functionConstants[1].second == 3);
    assert(g.writesDepth && g.readsRenderTargets && !back.functionInfos["kernel_x"].writesDepth);
    assert(g.argumentIds.at(2).size() == 2 && g.argumentIds.at(2)[1][0] == -1 && g.argumentIds.at(2)[0][3] == 4 && g.argumentSizes.at(2) == 64);
    const EmbeddedSampler &t = g.embeddedSamplers[0];
    assert(t.widthAddressMode == EmbeddedSampler::AddressMode::Repeat && t.mipmapFilter == EmbeddedSampler::MipFilter::Linear &&
           t.usesNormalizedCoordinates && t.compareFunction == EmbeddedSampler::CompareFunction::Less && t.anisotropyLevel == 8 &&
           t.lodMin == 0.5f && t.lodMax == 12.f);

    const char other[] = "another metallib, same size...................";
    assert(!a2s_cache::decode(file, other, sizeof other, got, back));          // not this input
    for (size_t n = 0; n < file.size(); n += 7)                                  // cut short anywhere
        assert(!a2s_cache::decode(file.substr(0, n), input, sizeof input, got, back));
    for (size_t i = 0; i < file.size(); i++) {                                   // any one byte changed
        std::string bad = file;
        bad[i] ^= 0x40;
        assert(!a2s_cache::decode(bad, input, sizeof input, got, back));
    }
    puts("ok");
}
