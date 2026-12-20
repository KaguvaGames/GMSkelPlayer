// SKELPLAYER_RUN=autotest, speed or shots, -autotest on the command line, or ?autotest=1 in a browser. Without any: the demo.
mode = "";
if (os_browser == browser_not_a_browser) mode = environment_get_variable("SKELPLAYER_RUN");
for (var i = 0; i <= parameter_count(); i++) {
    if (string_pos("autotest", parameter_string(i)) > 0) mode = "autotest";
    if (string_pos("speedtest", parameter_string(i)) > 0) mode = "speed";
    if (string_pos("demoshots", parameter_string(i)) > 0) mode = "shots";
}
if (os_browser == browser_not_a_browser && file_exists("skelplayer_run.txt")) {   // phones: the test build carries this file
    var f = file_text_open_read("skelplayer_run.txt");
    mode = string_trim(file_text_read_string(f));
    file_text_close(f);
}
demo_begin();
if (mode == "autotest") test_begin();
if (mode == "speed") demo_speed_begin();
global.shot = 0;
