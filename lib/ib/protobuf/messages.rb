# frozen_string_literal: true

$LOAD_PATH.unshift(__dir__ + "/messages") unless $LOAD_PATH.include?(__dir__ + "/messages")

Dir[File.join(__dir__, "messages", "*_pb.rb")].sort.each do |file|
  require file
end
