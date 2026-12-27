// Included only in the opt-in room trial, inside the extension namespace.
class OpenRCClubClient : public RefCounted {
    GDCLASS(OpenRCClubClient, RefCounted)
    std::unique_ptr<mp::Invitation> invitation_;
    std::unique_ptr<mp::club::Client> worker_;
    int64_t generation_ = 0;

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("join", "directory", "work", "manifest"), &OpenRCClubClient::join);
        ClassDB::bind_method(D_METHOD("start", "port", "cert_dir", "manifest", "address"), &OpenRCClubClient::start);
        ClassDB::bind_method(D_METHOD("steady_usec"), &OpenRCClubClient::steady_usec);
        ClassDB::bind_method(D_METHOD("elapsed_usec"), &OpenRCClubClient::elapsed_usec);
        ClassDB::bind_method(D_METHOD("progress", "stage"), &OpenRCClubClient::progress);
        ClassDB::bind_method(D_METHOD("stop"), &OpenRCClubClient::stop);
        ClassDB::bind_method(D_METHOD("poll"), &OpenRCClubClient::poll);
        ClassDB::bind_method(D_METHOD("submit", "row"), &OpenRCClubClient::submit);
    }

public:
    String join(const String &directory, const String &work, const String &manifest) {
        if (worker_ || manifest != mp::club::manifest.data()) return "Club client unavailable.";
        try {
            auto invitation = std::make_unique<mp::Invitation>(directory.utf8().get_data(), work.utf8().get_data());
            worker_ = std::make_unique<mp::club::Client>(invitation->port, invitation->credentials, invitation->address);
            invitation_ = std::move(invitation);
            generation_ = 0;
            return {};
        } catch (const std::exception &e) {
            return String(e.what());
        }
    }

    bool start(int64_t port, const String &dir, const String &manifest, const String &address) {
        if (worker_ || port <= 0 || port > 65535 || !dir.is_absolute_path() ||
            manifest != mp::club::manifest.data() || address.is_empty() || address.length() > 15) return false;
        generation_ = 0;
        try {
            worker_ = std::make_unique<mp::club::Client>(uint16_t(port), dir.utf8().get_data(), address.utf8().get_data());
            return true;
        } catch (const std::exception &) {
            return false;
        }
    }
    int64_t steady_usec() const { return mp::club::micros(); }
    int64_t elapsed_usec() const { return worker_ ? worker_->elapsed_usec() : 0; }
    bool progress(int64_t stage) { return worker_ && stage > 0 && stage <= 255 && worker_->progress(uint32_t(stage)); }
    void stop() {
        worker_.reset();
        invitation_.reset();
    }

    bool submit(const Dictionary &row) {
        if (!worker_ || !row.has_all(Array::make("status", "generation", "epoch", "tick", "capture_usec",
                                                 "position", "attitude", "rpm", "surfaces"))) return false;
        const int64_t generation = row["generation"], tick = row["tick"], epoch = row["epoch"];
        const int64_t usec = row["capture_usec"];
        if (generation <= 0 || (generation_ && generation != generation_) || tick < 0 || tick > UINT32_MAX ||
            epoch <= 0 || epoch > UINT32_MAX || usec < 0) return false;
        const String name = row["status"];
        mp::Status status{};
        if (name == "held") status = mp::Status::held;
        else if (name == "active") status = mp::Status::active;
        else if (name == "crashed") status = mp::Status::crashed;
        else return false;
        const PackedFloat64Array position = row["position"], attitude = row["attitude"];
        const Dictionary surfaces = row["surfaces"];
        if (position.size() != 3 || attitude.size() != 4) return false;
        mp::Pose pose;
        pose.tick = uint32_t(tick);
        std::copy_n(position.ptr(), 3, pose.position_m.begin());
        std::copy_n(attitude.ptr(), 4, pose.attitude.begin());
        pose.prop_rpm = double(row["rpm"]);
        for (size_t i = 0; i < pose.surface_deg.size(); ++i) {
            if (!surfaces.has(surface_names[i])) return false;
            pose.surface_deg[i] = double(surfaces[surface_names[i]]);
        }
        generation_ = generation;
        return worker_->submit(pose, status, uint64_t(epoch), usec);
    }

    Dictionary poll() {
        Dictionary out;
        if (!worker_) return out;
        auto update = worker_->poll();
        out["error"] = String(update.error.c_str());
        out["subject"] = update.subject;
        out["synced"] = update.synced;
        out["admitted"] = update.admitted;
        out["confirmed_hold_tick"] = update.confirmed_hold_tick;
        out["now_usec"] = update.now_usec;
        out["poll_usec"] = update.poll_usec;
        out["first_resume_enqueued_usec"] = update.first_resume_enqueued_usec;
        out["spread_usec"] = update.spread_usec;
        out["utc"] = update.utc;
        out["probe_radius_usec"] = update.probe_radius_usec;
        out["slew_remaining_usec"] = update.slew_remaining_usec;
        if (update.utc) {
            out["stable_phase_usec"] = update.stable_phase_usec;
            out["max_mapping_error_usec"] = update.max_mapping_error_usec;
        }
        Array rows;
        constexpr const char *states[] = {"removed", "held", "active", "crashed"};
        for (size_t i = 0; i < update.count; ++i) {
            auto &sample = update.rows[i];
            auto row = OpenRCFlightCodec::pose_row(sample.pose);
            row["capture_usec"] = int64_t(sample.pose.capture_ms) * 1000;
            row["received_usec"] = sample.received_usec;
            row["baseline"] = sample.baseline;
            row["status"] = states[size_t(sample.status)];
            rows.push_back(row);
        }
        out["rows"] = rows;
        return out;
    }
};
