#include <rime_api.h>

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    RIME_STRUCT(RimeTraits, traits);
    traits.shared_data_dir = argv[1];
    traits.user_data_dir = argv[2];
    traits.app_name = "rime.keigo";
    traits.min_log_level = 2;
    auto api = rime_get_api();
    api->setup(&traits);
    api->deployer_initialize(&traits);
    return api->deploy() ? 0 : 1;
}
