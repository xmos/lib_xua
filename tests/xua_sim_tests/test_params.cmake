# Build configurations for tests, from a test parameter file.
#
# Copy this file beside a library's tests and include() it. It reads the file
# that test_support's TestParams class reads in pytest, so the parameters of a
# test are written once, and TestParams.check_cmake() checks that this copy and
# that class agree. See "Test parameters" in the test_support documentation.
#
#     test_params_configs(<out> <file> <test> [WHERE <param> <value>...])
#
# Sets <out> to the names of the build configurations that <test> runs at any
# test level of <file>, and <out>_<config>_<param> to the value of each
# parameter in a configuration's name. WHERE keeps the configurations with the
# given parameter values, for a build directory that holds only those. It is
# an error if two configurations with the same name differ in such a parameter,
# or if two of these variables have the same name.
#
#     test_params_configs(configs ${CMAKE_CURRENT_LIST_DIR}/../test_params.json ${PROJECT_NAME})
#     foreach(config IN LISTS configs)
#         set(APP_COMPILER_FLAGS_${config} -DCOUNT=${configs_${config}_count})
#     endforeach()

# Convert a JSON array of numbers or strings into a CMake list
function(_test_params_list json_array out)
    set(values "")
    string(JSON length LENGTH "${json_array}")
    if(length GREATER 0)
        math(EXPR last "${length} - 1")
        foreach(index RANGE ${last})
            string(JSON value GET "${json_array}" ${index})
            list(APPEND values "${value}")
        endforeach()
    endif()
    set(${out} "${values}" PARENT_SCOPE)
endfunction()

function(test_params_configs out file test)
    file(READ "${file}" json)
    if(NOT CMAKE_SCRIPT_MODE_FILE)
        # Configure again when the parameters change
        set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${file}")
    endif()
    string(JSON name_template GET "${json}" config_name)

    # Every level names the same parameters. WHERE can name only those.
    set(param_names "")
    string(JSON level MEMBER "${json}" levels 0)
    string(JSON param_count LENGTH "${json}" levels "${level}")
    math(EXPR param_last "${param_count} - 1")
    foreach(index RANGE ${param_last})
        string(JSON param MEMBER "${json}" levels "${level}" ${index})
        list(APPEND param_names "${param}")
    endforeach()

    # Only the first of the other arguments is a keyword: a name or a value
    # can be WHERE, or a false constant such as OFF. Read the arguments by
    # index: an argument with a semicolon in it is one argument, not a list.
    set(filter_names "")
    if(ARGC GREATER 3)
        math(EXPR odd "${ARGC} % 2")
        if(NOT "${ARGV3}" STREQUAL "WHERE")
            message(FATAL_ERROR "test_params_configs: unexpected arguments ${ARGN}")
        elseif(ARGC EQUAL 4 OR odd)
            message(FATAL_ERROR "test_params_configs: WHERE takes pairs of <param> <value>")
        endif()
        math(EXPR last "${ARGC} - 2")
        foreach(index RANGE 4 ${last} 2)
            math(EXPR next "${index} + 1")
            # string(CONCAT) where a value is stored: set() takes the value
            # PARENT_SCOPE as its option, also in quotes
            string(CONCAT param "${ARGV${index}}")
            list(FIND param_names "${param}" position)
            if(position EQUAL -1)
                message(FATAL_ERROR "test_params_configs: WHERE names the unknown parameter ${param}")
            endif()
            list(FIND filter_names "${param}" position)
            if(NOT position EQUAL -1)
                message(FATAL_ERROR "test_params_configs: WHERE gives ${param} more than once")
            endif()
            string(CONCAT where_${param} "${ARGV${next}}")
            list(APPEND filter_names "${param}")
        endforeach()
    endif()

    # The "exclude" entries, as a list of values for each parameter each names
    string(JSON exclude_count ERROR_VARIABLE error LENGTH "${json}" exclude)
    if(error)
        set(exclude_count 0)
    endif()
    math(EXPR exclude_last "${exclude_count} - 1")
    if(exclude_count GREATER 0)
        foreach(entry RANGE ${exclude_last})
            set(exclude_names_${entry} "")
            string(JSON param_count LENGTH "${json}" exclude ${entry})
            math(EXPR param_last "${param_count} - 1")
            foreach(index RANGE ${param_last})
                string(JSON param MEMBER "${json}" exclude ${entry} ${index})
                string(JSON array GET "${json}" exclude ${entry} "${param}")
                _test_params_list("${array}" exclude_${entry}_${param})
                list(APPEND exclude_names_${entry} "${param}")
            endforeach()
        endforeach()
    endif()

    set(configs "")
    set(exported "")
    string(JSON level_count LENGTH "${json}" levels)
    math(EXPR level_last "${level_count} - 1")
    foreach(level_index RANGE ${level_last})
        string(JSON level MEMBER "${json}" levels ${level_index})

        # Every combination of the level's values, each as "|<param>=<value>|...|".
        # The test's own values for a parameter replace the level's.
        set(combinations "|")
        string(JSON param_count LENGTH "${json}" levels "${level}")
        math(EXPR param_last "${param_count} - 1")
        foreach(index RANGE ${param_last})
            string(JSON param MEMBER "${json}" levels "${level}" ${index})
            string(JSON array ERROR_VARIABLE error GET "${json}" tests "${test}" "${param}")
            if(error)
                string(JSON array GET "${json}" levels "${level}" "${param}")
            endif()
            _test_params_list("${array}" values)
            # Not if(DEFINED where_${param}): the caller can have such a variable
            list(FIND filter_names "${param}" position)
            if(NOT position EQUAL -1)
                list(FIND values "${where_${param}}" position)
                if(position EQUAL -1)
                    set(values "")
                else()
                    string(CONCAT values "${where_${param}}")
                endif()
            endif()
            set(extended "")
            foreach(combination IN LISTS combinations)
                foreach(value IN LISTS values)
                    list(APPEND extended "${combination}${param}=${value}|")
                endforeach()
            endforeach()
            set(combinations "${extended}")
        endforeach()

        foreach(combination IN LISTS combinations)
            # An "exclude" entry leaves out the combinations in which each
            # parameter it names has one of the values it lists
            set(excluded FALSE)
            if(exclude_count GREATER 0)
                foreach(entry RANGE ${exclude_last})
                    set(entry_matches TRUE)
                    foreach(param IN LISTS exclude_names_${entry})
                        set(param_matches FALSE)
                        foreach(value IN LISTS exclude_${entry}_${param})
                            string(FIND "${combination}" "|${param}=${value}|" position)
                            if(NOT position EQUAL -1)
                                set(param_matches TRUE)
                            endif()
                        endforeach()
                        if(NOT param_matches)
                            set(entry_matches FALSE)
                        endif()
                    endforeach()
                    if(entry_matches)
                        set(excluded TRUE)
                    endif()
                endforeach()
            endif()
            if(excluded)
                continue()
            endif()

            # Name the configuration after its parameters. Combinations that
            # differ only in a parameter the name leaves out share a configuration.
            set(config "${name_template}")
            string(REGEX MATCHALL "[^|]+" assignments "${combination}")
            foreach(assignment IN LISTS assignments)
                string(REGEX MATCH "^([^=]+)=(.*)$" matched "${assignment}")
                string(REPLACE "{${CMAKE_MATCH_1}}" "${CMAKE_MATCH_2}" config "${config}")
            endforeach()
            list(FIND configs "${config}" known)
            if(known EQUAL -1)
                list(APPEND configs "${config}")
            endif()
            foreach(assignment IN LISTS assignments)
                string(REGEX MATCH "^([^=]+)=(.*)$" matched "${assignment}")
                string(FIND "${name_template}" "{${CMAKE_MATCH_1}}" position)
                if(position EQUAL -1)
                    continue()
                endif()
                # "/" is not in a name or a value, so this key has one meaning
                set(key "build/${config}/${CMAKE_MATCH_1}")
                if(known EQUAL -1)
                    # Such as <out>_x_y_b_a: b_a of the configuration x_y, and a of x_y_b
                    set(variable "${out}_${config}_${CMAKE_MATCH_1}")
                    list(FIND exported "${variable}" position)
                    if(NOT position EQUAL -1)
                        message(FATAL_ERROR "test_params_configs: ${variable} is the variable of two "
                                            "parameters, each of a different configuration")
                    endif()
                    list(APPEND exported "${variable}")
                    string(CONCAT "${key}" "${CMAKE_MATCH_2}")
                    set(${variable} "${CMAKE_MATCH_2}" PARENT_SCOPE)
                elseif(NOT "${${key}}" STREQUAL "${CMAKE_MATCH_2}")
                    message(FATAL_ERROR "test_params_configs: config_name gives the name ${config} to "
                                        "${CMAKE_MATCH_1}=${${key}} and to ${CMAKE_MATCH_1}=${CMAKE_MATCH_2}")
                endif()
            endforeach()
        endforeach()
    endforeach()
    set(${out} "${configs}" PARENT_SCOPE)
endfunction()
