/* cache.h: the on-disk form of one AIR -> SPIR-V translation (the SPIR-V words and the OutputInfo Indium reads), so a
 * metallib an app loads on every launch is translated once. Only the file format lives here; where the files are kept
 * and the lookup are in air2spv.cpp and host_metal.cpp. Native byte order: a cache is private to one machine.
 *
 *   "SCA2S1\0\0"  u64 input size  u64 input hash  u64 spv size  spv bytes  <function infos>  u64 hash of all before
 *
 * A file that is short, damaged or from another format reads as a miss, never as a result. */
#pragma once
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <iridium/iridium.hpp>
#include <string>
#ifdef _WIN32   /* declared here, not from windows.h, whose names clash with LLVM's */
extern "C" __declspec(dllimport) int __stdcall MoveFileExA(const char *, const char *, unsigned long);
extern "C" __declspec(dllimport) unsigned long __stdcall GetCurrentProcessId(void);
#else
#include <unistd.h>
#endif

namespace a2s_cache {

/* a file name next to `path` that no other thread or process is writing */
inline std::string tmpName(const std::string &path) {
    static std::atomic<unsigned> n{0};
#ifdef _WIN32
    unsigned long pid = GetCurrentProcessId();
#else
    unsigned long pid = (unsigned long)getpid();
#endif
    return path + ".tmp" + std::to_string(pid) + "-" + std::to_string(n++);
}

/* moves a finished file over the real name in one step, so a reader sees all of it or none of it */
inline bool publish(const std::string &tmp, const std::string &path) {
#ifdef _WIN32
    return MoveFileExA(tmp.c_str(), path.c_str(), 1 /* MOVEFILE_REPLACE_EXISTING */) != 0;
#else
    return rename(tmp.c_str(), path.c_str()) == 0;
#endif
}

/* FNV-1a, seeded: the file name uses one seed and the check inside the file another, so a name clash is caught */
inline uint64_t fnv(const void *d, size_t n, uint64_t h = 1469598103934665603ull) {
    for (size_t i = 0; i < n; i++) { h ^= ((const unsigned char *)d)[i]; h *= 1099511628211ull; }
    return h;
}

struct Writer {
    std::string b;
    template <class T> void put(T v) { b.append((const char *)&v, sizeof v); }
    void bytes(const void *p, size_t n) { b.append((const char *)p, n); }
};

struct Reader {
    const char *p, *end;
    bool ok = true;
    template <class T> T get() {
        T v{};
        if (size_t(end - p) < sizeof v) { ok = false; return v; }
        memcpy(&v, p, sizeof v);
        p += sizeof v;
        return v;
    }
    const char *bytes(size_t n) {
        if (size_t(end - p) < n) { ok = false; return nullptr; }
        const char *r = p;
        p += n;
        return r;
    }
};

inline std::string encode(const void *input, size_t inputSize, const void *spv, size_t spvSize, const Iridium::OutputInfo &info) {
    Writer w;
    w.bytes("SCA2S1\0\0", 8);
    w.put<uint32_t>(uint32_t(sizeof(Iridium::FunctionInfo)));   /* a changed struct (a patch to Indium) is a different format */
    w.put<uint64_t>(inputSize);
    w.put<uint64_t>(fnv(input, inputSize, 0x9e3779b97f4a7c15ull));
    w.put<uint64_t>(spvSize);
    w.bytes(spv, spvSize);
    w.put<uint32_t>(uint32_t(info.functionInfos.size()));
    for (auto &[name, fi] : info.functionInfos) {
        w.put<uint32_t>(uint32_t(name.size()));
        w.bytes(name.data(), name.size());
        w.put<uint32_t>(uint32_t(fi.type));
        w.put<uint32_t>(uint32_t(fi.bindings.size()));
        for (auto &b : fi.bindings) {
            w.put<uint32_t>(uint32_t(b.type));
            w.put<uint64_t>(b.index);
            w.put<uint64_t>(b.internalIndex);
            w.put<uint32_t>(uint32_t(b.textureAccessType));
            w.put<uint64_t>(b.embeddedSamplerIndex);
        }
        w.put<uint32_t>(uint32_t(fi.embeddedSamplers.size()));
        for (auto &s : fi.embeddedSamplers) {
            w.put<uint8_t>(uint8_t(s.widthAddressMode)); w.put<uint8_t>(uint8_t(s.heightAddressMode)); w.put<uint8_t>(uint8_t(s.depthAddressMode));
            w.put<uint8_t>(uint8_t(s.magnificationFilter)); w.put<uint8_t>(uint8_t(s.minificationFilter)); w.put<uint8_t>(uint8_t(s.mipmapFilter));
            w.put<uint8_t>(s.usesNormalizedCoordinates); w.put<uint8_t>(uint8_t(s.compareFunction));
            w.put<uint8_t>(s.anisotropyLevel); w.put<uint8_t>(uint8_t(s.borderColor));
            w.put<float>(s.lodMin); w.put<float>(s.lodMax);
        }
        /* what Scion's patch to Indium adds to FunctionInfo */
        w.put<uint32_t>(uint32_t(fi.functionConstants.size()));
        for (auto &[cname, idx] : fi.functionConstants) {
            w.put<uint32_t>(uint32_t(cname.size()));
            w.bytes(cname.data(), cname.size());
            w.put<uint64_t>(idx);
        }
        w.put<uint8_t>(fi.writesDepth);
        w.put<uint8_t>(fi.readsRenderTargets);
        w.put<uint32_t>(uint32_t(fi.argumentIds.size()));
        for (auto &[buf, list] : fi.argumentIds) {
            w.put<uint64_t>(buf);
            w.put<uint32_t>(uint32_t(list.size()));
            for (auto &a : list) for (int64_t v : a) w.put<int64_t>(v);
        }
        w.put<uint32_t>(uint32_t(fi.argumentSizes.size()));
        for (auto &[buf, size] : fi.argumentSizes) { w.put<uint64_t>(buf); w.put<uint64_t>(size); }
    }
    w.put<uint64_t>(fnv(w.b.data(), w.b.size()));
    return w.b;
}

/* true and the result in `info` and `spv` when `file` is a good translation of exactly this input */
inline bool decode(const std::string &file, const void *input, size_t inputSize, std::string &spv, Iridium::OutputInfo &info) {
    if (file.size() < 8 + 4 + 3 * 8 + 4 + 8) return false;
    uint64_t sum;
    memcpy(&sum, file.data() + file.size() - 8, 8);
    if (sum != fnv(file.data(), file.size() - 8)) return false;
    Reader r{file.data(), file.data() + file.size() - 8};
    if (memcmp(r.bytes(8), "SCA2S1\0\0", 8) != 0 || !r.ok) return false;
    if (r.get<uint32_t>() != uint32_t(sizeof(Iridium::FunctionInfo))) return false;
    if (r.get<uint64_t>() != inputSize || r.get<uint64_t>() != fnv(input, inputSize, 0x9e3779b97f4a7c15ull)) return false;
    uint64_t spvSize = r.get<uint64_t>();
    if (!r.ok || spvSize % 4 || spvSize > size_t(r.end - r.p)) return false;
    spv.assign(r.bytes(spvSize), spvSize);
    Iridium::OutputInfo out;
    uint32_t nf = r.get<uint32_t>();
    for (uint32_t i = 0; r.ok && i < nf; i++) {
        uint32_t nl = r.get<uint32_t>();
        if (!r.ok || nl > size_t(r.end - r.p)) return false;
        std::string name(r.bytes(nl), nl);
        Iridium::FunctionInfo fi;
        fi.type = Iridium::FunctionType(r.get<uint32_t>());
        uint32_t nb = r.get<uint32_t>();
        for (uint32_t j = 0; r.ok && j < nb; j++) {
            Iridium::BindingInfo b;
            b.type = Iridium::BindingType(r.get<uint32_t>());
            b.index = r.get<uint64_t>();
            b.internalIndex = r.get<uint64_t>();
            b.textureAccessType = Iridium::TextureAccessType(r.get<uint32_t>());
            b.embeddedSamplerIndex = r.get<uint64_t>();
            fi.bindings.push_back(b);
        }
        uint32_t ns = r.get<uint32_t>();
        for (uint32_t j = 0; r.ok && j < ns; j++) {
            Iridium::EmbeddedSampler s;
            using E = Iridium::EmbeddedSampler;
            s.widthAddressMode = E::AddressMode(r.get<uint8_t>()); s.heightAddressMode = E::AddressMode(r.get<uint8_t>());
            s.depthAddressMode = E::AddressMode(r.get<uint8_t>());
            s.magnificationFilter = E::Filter(r.get<uint8_t>()); s.minificationFilter = E::Filter(r.get<uint8_t>());
            s.mipmapFilter = E::MipFilter(r.get<uint8_t>());
            s.usesNormalizedCoordinates = r.get<uint8_t>() != 0; s.compareFunction = E::CompareFunction(r.get<uint8_t>());
            s.anisotropyLevel = r.get<uint8_t>(); s.borderColor = E::BorderColor(r.get<uint8_t>());
            s.lodMin = r.get<float>(); s.lodMax = r.get<float>();
            fi.embeddedSamplers.push_back(s);
        }
        uint32_t nc = r.get<uint32_t>();
        for (uint32_t j = 0; r.ok && j < nc; j++) {
            uint32_t cl = r.get<uint32_t>();
            if (!r.ok || cl > size_t(r.end - r.p)) return false;
            std::string cname(r.bytes(cl), cl);
            fi.functionConstants.emplace_back(std::move(cname), size_t(r.get<uint64_t>()));
        }
        fi.writesDepth = r.get<uint8_t>() != 0;
        fi.readsRenderTargets = r.get<uint8_t>() != 0;
        uint32_t na = r.get<uint32_t>();
        for (uint32_t j = 0; r.ok && j < na; j++) {
            uint64_t buf = r.get<uint64_t>();
            uint32_t m = r.get<uint32_t>();
            if (!r.ok || m > size_t(r.end - r.p) / 32) return false;
            auto &list = fi.argumentIds[size_t(buf)];
            for (uint32_t k = 0; k < m; k++) {
                std::array<int64_t, 4> a;
                for (auto &v : a) v = r.get<int64_t>();
                list.push_back(a);
            }
        }
        uint32_t nz = r.get<uint32_t>();
        for (uint32_t j = 0; r.ok && j < nz; j++) { uint64_t buf = r.get<uint64_t>(); fi.argumentSizes[size_t(buf)] = size_t(r.get<uint64_t>()); }
        if (!r.ok) return false;
        out.functionInfos[name] = std::move(fi);
    }
    if (!r.ok || r.p != r.end) return false;
    info = std::move(out);
    return true;
}

} // namespace a2s_cache
