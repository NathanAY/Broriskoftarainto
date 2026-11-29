# The shared UI theme (src/ui/theme/game_theme.tres): fonts, colours and panel
# styles live there, and scenes only name a type variation.
class_name GameThemeTest
extends GdUnitTestSuite

const THEME_PATH := "res://src/ui/theme/game_theme.tres"


func _scene_files(dir_path: String) -> Array[String]:
    var found: Array[String] = []
    for file_name in DirAccess.get_files_at(dir_path):
        if file_name.ends_with(".tscn"):
            found.append(dir_path.path_join(file_name))
    for sub_dir in DirAccess.get_directories_at(dir_path):
        found.append_array(_scene_files(dir_path.path_join(sub_dir)))
    return found


func test_every_variation_a_scene_names_exists_in_the_project_theme() -> void:
    var theme: Theme = load(THEME_PATH)
    var pattern := RegEx.create_from_string("theme_type_variation = &\"([^\"]+)\"")
    var missing: Array[String] = []
    for scene_path in _scene_files("res://src"):
        var text := FileAccess.get_file_as_string(scene_path)
        for hit in pattern.search_all(text):
            var variation := hit.get_string(1)
            if not theme.get_type_list().has(variation):
                missing.append("%s -> %s" % [scene_path, variation])
    # A typo'd variation silently renders as the plain control, so list them all.
    assert_array(missing).is_empty()


func test_project_uses_the_theme_so_a_label_variation_takes_its_look_from_it() -> void:
    assert_str(ProjectSettings.get_setting("gui/theme/custom")).is_equal(THEME_PATH)

    var theme: Theme = load(THEME_PATH)
    var label: Label = auto_free(Label.new())
    label.theme_type_variation = &"TitleLabel"
    add_child(label)

    assert_int(label.get_theme_font_size("font_size")).is_equal(theme.get_font_size("font_size", "TitleLabel"))
    assert_object(label.get_theme_color("font_color")).is_equal(theme.get_color("font_color", "TitleLabel"))
    # A variation must differ from the plain label, or it is not doing anything.
    assert_bool(theme.get_font_size("font_size", "TitleLabel") != theme.get_font_size("font_size", "CaptionLabel")).is_true()
