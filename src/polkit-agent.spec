# Marker package: Mandara Shell already provides the PolicyKit authentication
# agent, so gparted must not pull in a second agent package.
Name: alyss-polkit-agent
Version: 1.0
Release: 1
Summary: Mandara Shell provides the PolicyKit authentication agent
License: Apache-2.0
BuildArch: noarch
Provides: PolicyKit-authentication-agent

%description
Alyss uses the PolicyKit authentication agent that is built into Mandara
Shell. This package only records that the agent is available.

%files
