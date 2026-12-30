# Cocotb harness for the SR-Byter CPU.

find_program(MAKE_EXECUTABLE NAMES make gmake REQUIRED)

set(BYTER_SIM_DIR "${CMAKE_CURRENT_SOURCE_DIR}/sim")
set(BYTER_VENV "${CMAKE_SOURCE_DIR}/.venv" CACHE PATH
    "Python virtual environment containing cocotb")
option(BYTER_CREATE_VENV
    "Create the venv and install test/requirements.txt if cocotb is missing" ON)

# Find cocotb either in the active environment or in a known venv.
find_program(COCOTB_CONFIG NAMES cocotb-config)
if(NOT COCOTB_CONFIG)
  set(_byter_venv_candidates
    "$ENV{VIRTUAL_ENV}"
    "${BYTER_VENV}"
    "${CMAKE_SOURCE_DIR}/.venv"
    "${CMAKE_CURRENT_SOURCE_DIR}/sim/.venv"
    "${CMAKE_SOURCE_DIR}/sdk/.venv"
  )
  foreach(_candidate IN LISTS _byter_venv_candidates)
    if(_candidate AND EXISTS "${_candidate}/bin/cocotb-config")
      set(COCOTB_CONFIG "${_candidate}/bin/cocotb-config")
      set(BYTER_VENV "${_candidate}")
      break()
    endif()
  endforeach()
endif()

if(NOT COCOTB_CONFIG)
  if(BYTER_CREATE_VENV)
    find_package(Python3 COMPONENTS Interpreter REQUIRED)
    if(NOT EXISTS "${BYTER_VENV}/bin/python")
      message(STATUS "Creating cocotb venv at ${BYTER_VENV}")
      execute_process(
        COMMAND "${Python3_EXECUTABLE}" -m venv "${BYTER_VENV}"
        RESULT_VARIABLE _byter_venv_result
      )
      if(NOT _byter_venv_result EQUAL 0)
        message(FATAL_ERROR "Failed to create venv at ${BYTER_VENV}")
      endif()
    endif()

    message(STATUS "Installing test/requirements.txt into ${BYTER_VENV}")
    execute_process(
      COMMAND "${BYTER_VENV}/bin/python" -m pip install -q
              -r "${CMAKE_CURRENT_SOURCE_DIR}/requirements.txt"
      RESULT_VARIABLE _byter_pip_result
    )
    if(NOT _byter_pip_result EQUAL 0)
      message(FATAL_ERROR "Failed to install test/requirements.txt into ${BYTER_VENV}")
    endif()
    set(COCOTB_CONFIG "${BYTER_VENV}/bin/cocotb-config")
  endif()
endif()

if(NOT EXISTS "${COCOTB_CONFIG}")
  message(FATAL_ERROR
    "cocotb-config not found. Create/activate a venv with "
    "'pip install -r test/requirements.txt' or set -DBYTER_VENV=<path>.")
endif()

get_filename_component(BYTER_COCOTB_BIN "${COCOTB_CONFIG}" DIRECTORY)
get_filename_component(_byter_cocotb_root "${BYTER_COCOTB_BIN}" DIRECTORY)
set(BYTER_COCOTB_ENV "PATH=${BYTER_COCOTB_BIN}:$ENV{PATH}")
if(EXISTS "${_byter_cocotb_root}/pyvenv.cfg")
  list(APPEND BYTER_COCOTB_ENV "VIRTUAL_ENV=${_byter_cocotb_root}")
endif()

set(BYTER_SIM_BUILD "${CMAKE_CURRENT_BINARY_DIR}/sim_build")
set(BYTER_RESULTS "${CMAKE_CURRENT_BINARY_DIR}/results.xml")

set(BYTER_SIM_COMMAND
  ${CMAKE_COMMAND} -E env
    ${BYTER_COCOTB_ENV}
    "ASM_BIN=$<TARGET_FILE:byter-asm>"
  ${MAKE_EXECUTABLE} -C "${BYTER_SIM_DIR}"
    SIM=verilator
    "SIM_BUILD=${BYTER_SIM_BUILD}"
    "COCOTB_RESULTS_FILE=${BYTER_RESULTS}"
)

# Run the cocotb simulation with Verilator.
add_custom_target(sim
  COMMAND ${BYTER_SIM_COMMAND}
  DEPENDS byter-asm
  USES_TERMINAL
  VERBATIM
)

add_test(NAME byter-demo COMMAND ${BYTER_SIM_COMMAND})
