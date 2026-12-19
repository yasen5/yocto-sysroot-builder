#include <opencv2/cudaarithm.hpp>
#include <opencv2/cudafilters.hpp>
#include <opencv2/cudaimgproc.hpp>
#include <opencv2/cudawarping.hpp>
#include <opencv2/imgproc.hpp>

#include <iostream>

int main() {
  if (cv::cuda::getCudaEnabledDeviceCount() < 1) return 1;
  cv::cuda::GpuMat input, gray, sum, resized, filtered;
  input.upload(cv::Mat(16, 16, CV_8UC3, cv::Scalar(10, 10, 10)));
  cv::cuda::cvtColor(input, gray, cv::COLOR_BGR2GRAY);
  cv::cuda::add(gray, gray, sum);
  cv::cuda::resize(sum, resized, cv::Size(8, 8));
  cv::cuda::createGaussianFilter(CV_8UC1, CV_8UC1, cv::Size(3, 3), 1.0)
      ->apply(resized, filtered);
  cv::Mat result;
  filtered.download(result);
  if (result.rows != 8 || result.cols != 8 || cv::countNonZero(result != 20)) return 1;
  std::cout << "OpenCV CUDA arithmetic, color conversion, resize and filtering passed\n";
}
