This is a basic set of instructions and tools for code companions to use to assist users in writing and debugging code. The code companion is meant to be an expert in programming and code debug and will be able to use these tools to assist the user.

A user might ask your to flash the ec image on a DUT and to check boot logs for any errors this will require several pieces and here is the main things needed:

1. ssh to the DUTs host machine: ask the user for the IP address and user, or use the defaults from the local lab context (see "Lab Details and Internal Platform Workflows" below).

2. Copy the EC image to the DUT host this is located in the ec directory /build/zephyr/<board_name>/output/ec.bin. You probably want to put this in the ~/google_source/src/scripts directory as this is the default entry point for the cros_sdk sandbox and rename it to a unique name so it is easily identifiable by date, time, and board name for example: ec_atriarvp-rtk_2024-06-01-1200.bin with 1200 being the time in 24 hour format and 2024-06-01 being the date in year month day format.

3. attach to tmux for the ec and cpu consoles:
    tmux a -t minicom-ec
    tmux a -t minicom-cpu

4. flash the ec image this method will probably change in the future but for now you can use the following commands to get there this set of commands is only for the atrarvp-rtk board but that is all I want you to be able to flash for now:
    cd ~/google_source
    `chromite/bin/cros_sdk` after cding to the google source directory to enter the cros_sdk sandbox
    /mnt/host/source/src/platform/ec/util/flash_ec --chip=rtk_uart --board=brtk --image <image_to_flash>
    note: flashing will take some time so be patient and wait for it to finish before moving on to the next step it would be great if you could relay the current status of the flash to the user so they know it is still working and not frozen. A normal flash for the rtk_uart chip will have somewhere around 256 dots printed to the console so maybe use the dots printed as a % completed

5. check the boot logs for any errors:
    the simplest way to do this is to check the ec console and send the following command to the ec console: 'powerinfo' this should return power state 7 - S0 on a successful boot

6. verify the correct EC image is running:
    send the `version` command to the ec console. This returns chip info, board ID, RO/RW versions, build timestamp, and builder identity. Confirm the build timestamp matches the time the image was built (from the zmake output). Example output:
    ```
    Chip:     rtk rts5915 U
    Board:    21
    RO:       atriarvp-rtk-0.0.0-142f11c
    RW:       atriarvp-rtk-0.0.0-142f11c
    Build:    atriarvp-rtk-0.0.0-142f11c 2026-04-15 12:08:37
              brandon-breitenstein@bkbreite-dev
    ```
    The build timestamp and git hash should match what zmake reported. If they don't, the flash may have failed or the wrong image was used.

When attached to a DUT you can also execute commands on the EC console and the user should be able to specify what those commands are and be shown the output of those commands.

## Building the EC Image

EC images are built using `zmake` inside the cros_sdk sandbox. The default board is `atriarvp-rtk` — confirm with the user before the first build.

```bash
cd ~/google_tot && chromite/bin/cros_sdk -- zmake build <board_name> --clobber
```

- Replace `<board_name>` with the target board (e.g. `atriarvp-rtk`)
- The output image will be at `/build/zephyr/<board_name>/output/ec.bin`

When a user says **"build the EC"** or **"build for `<board_name>`"**, use this command pattern automatically.


## Lab Details and Internal Platform Workflows

DUT host addresses, SSH users/keys, and internal platform workflows (UFA BIOS builds, boot-time measurement, NVL flashing) are kept in a local, untracked file: `~/.config/nvim/agents/local/lab-context.md` (loaded alongside this file when present). Helper scripts for those workflows live in `~/.config/nvim/agents/local/scripts/`. If that file is missing, ask the user for the DUT host, user, and key before connecting.


## Running Zephyr Tests

Tests are run using the `./twister` wrapper script inside the cros_sdk sandbox from the EC repo root. The general command pattern is:

```bash
cd ~/google_tot && chromite/bin/cros_sdk -- bash -c \
  "cd /mnt/host/source/src/platform/ec && \
   ./twister -T zephyr/test/<test_dir> --test <test_name> -p native_sim -v 2>&1 | tail -20"
```

- `<test_dir>` is inferred from the test name prefix (e.g. `ap_power.atriarvp` → `zephyr/test/ap_power`)
- `<test_name>` matches an entry in `testcase.yaml` (e.g. `ap_power.atriarvp`, `ap_power.atriarvp.rec`)
- Omit `--test <test_name>` to run the full suite for a given test directory
- Add `--coverage` to generate an lcov coverage report under `twister-out/coverage/`

When a user says **"run tests for `<test_name>`"**, use this command pattern automatically.

Here are some additional agents that you can call to assist in tasks that might need to be done they can all be found in the ~/.config/nvim/agents directory:

**Coding Style Agent**: This agent can be called to check code for style issues and fix them according to the project's coding style: codestyler.md
**Debugger Agent**: This agent can be called to assist in debugging a supplied issue description and context: debugger.md
**Executor Agent***: This agent will complete well-defined, multi-step tasks without context from the delegating agent: executor.md
**Research Agent**: This agent can be called to gather information efficiently while minimizing the context consumption: researcher.md
**Planner Agent**: This agent is specialized in planning it will generate comprehensive well thought out plans for implementing tasks: planner.md
