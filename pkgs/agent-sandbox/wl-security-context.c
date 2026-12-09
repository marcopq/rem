// wl-security-context: create a Wayland socket for a sandbox (wp_security_context_v1) and exit.
// Usage: wl-security-context <socket path> <close fd> <app id>
//
// Clients that connect to <socket path> are marked as sandboxed: Hyprland only offers them its
// allowlist of protocols (windows, input while focused, clipboard, GPU buffers) and hides the
// privileged ones (screen capture, virtual keyboard and pointer, other clients' windows,
// clipboard managers, layer shell). The compositor keeps serving the socket after this program
// exits, until <close fd> (the read end of a pipe) hangs up, i.e. until the caller closes the
// pipe's write end. The caller removes the socket file afterwards.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <wayland-client.h>

#include "security-context-v1-client-protocol.h"

static struct wp_security_context_manager_v1 *manager;

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface,
                   uint32_t version) {
  if (strcmp(interface, wp_security_context_manager_v1_interface.name) == 0)
    manager = wl_registry_bind(registry, name, &wp_security_context_manager_v1_interface, 1);
}

static void global_remove(void *data, struct wl_registry *registry, uint32_t name) {}

static const struct wl_registry_listener registry_listener = {global, global_remove};

int main(int argc, char **argv) {
  if (argc != 4) {
    fprintf(stderr, "Usage: wl-security-context <socket path> <close fd> <app id>\n");
    return 2;
  }
  const char *path = argv[1];
  int close_fd = atoi(argv[2]);
  const char *app_id = argv[3];

  struct wl_display *display = wl_display_connect(NULL);
  if (!display) {
    fprintf(stderr, "wl-security-context: cannot connect to the Wayland compositor\n");
    return 1;
  }
  struct wl_registry *registry = wl_display_get_registry(display);
  wl_registry_add_listener(registry, &registry_listener, NULL);
  if (wl_display_roundtrip(display) < 0 || !manager) {
    fprintf(stderr, "wl-security-context: the compositor has no wp_security_context_manager_v1\n");
    return 1;
  }

  struct sockaddr_un addr = {.sun_family = AF_UNIX};
  if (strlen(path) >= sizeof addr.sun_path) {
    fprintf(stderr, "wl-security-context: socket path too long\n");
    return 1;
  }
  strcpy(addr.sun_path, path);
  int listen_fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (listen_fd < 0 || bind(listen_fd, (struct sockaddr *)&addr, sizeof addr) < 0 ||
      listen(listen_fd, 16) < 0) {
    perror("wl-security-context");
    return 1;
  }

  struct wp_security_context_v1 *context =
      wp_security_context_manager_v1_create_listener(manager, listen_fd, close_fd);
  wp_security_context_v1_set_sandbox_engine(context, "rem.agent-sandbox");
  wp_security_context_v1_set_app_id(context, app_id);
  wp_security_context_v1_commit(context);
  wp_security_context_v1_destroy(context);
  // A protocol error (e.g. a refused context) shows up here.
  if (wl_display_roundtrip(display) < 0) {
    fprintf(stderr, "wl-security-context: the compositor refused the security context\n");
    unlink(path);
    return 1;
  }
  close(listen_fd);
  wl_display_disconnect(display);
  return 0;
}
