{ pkgs, module }:
pkgs.testers.runNixOSTest {
  name = "eve-online-module";

  nodes.machine = {
    imports = [ module ];

    programs.eve-online.enable = true;

    users.users.player.isNormalUser = true;
  };

  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.succeed("su - player -c 'eve-online --help'")
    machine.succeed("test -f /run/current-system/sw/share/applications/eve-online.desktop")
    machine.succeed("test -d /run/opengl-driver/lib")
    machine.succeed("test -d /run/opengl-driver-32/lib")
    machine.succeed("test ! -e /home/player/.local/share/eve-online")
    machine.fail("eve-online --install")
  '';
}
