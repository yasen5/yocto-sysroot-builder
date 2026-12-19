#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <NvInfer.h>
#include <opencv2/cudaimgproc.hpp>
#include <opencv2/objdetect.hpp>
#include <wpi/apriltag/AprilTagDetector.hpp>
#include <wpi/fields/Field.hpp>
#include <wpi/nt/NetworkTableInstance.hpp>

int main() {
  cv::CascadeClassifier classifier;
  return wpi::nt::NetworkTableInstance::GetDefault().IsConnected();
}
